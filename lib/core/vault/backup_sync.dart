import 'dart:async';

import 'package:flutter/foundation.dart';

import '../storage/stick_monitor.dart';
import '../storage/stick_storage.dart';
import 'entry.dart';
import 'vault.dart';
import 'vault_contents.dart';
import 'vault_files.dart';
import 'vault_header.dart';
import 'vault_index.dart';
import 'vault_repository.dart';

enum SyncStep {
  /// Den offenen Stick abziehen.
  removeOrigin,

  /// Zweiten Stick anstecken.
  insertOther,

  /// Android braucht für den zweiten Stick eine Freigabe.
  otherNeedsAccess,

  /// Der zweite Stick ist neuer – welcher Stand gilt?
  confirmDirection,

  /// Neueren Stand auch auf den ersten Stick bringen: ihn wieder anstecken.
  reinsertOrigin,

  /// Liest oder schreibt gerade.
  working,

  /// Fertig. Ersten Stick wieder anstecken, um weiterzuarbeiten.
  done,

  /// Abgebrochen mit Fehler.
  failed,
}

/// Abgleich mit dem Backup-Stick (Sync-Modus, 60-Sekunden-Fenster).
///
/// Regel: Der neuere Stand (höhere Index-Version) gewinnt; ist der andere
/// Stick neuer, entscheidet der Mensch. Getrennt auf beiden Sticks gemachte
/// Änderungen werden noch nicht zusammengeführt (siehe ARCHITEKTUR.md).
final class BackupSync extends ChangeNotifier {
  BackupSync({
    required this.origin,
    required this._originHeader,
    required this._vault,
    required this._contents,
    required this._repo,
    required this.onTimeout,
    required this.onExternalActivity,
    this.window = const Duration(seconds: 60),
    Map<String, Uint8List> originObjects = const {},
    this._originHave = const {},
  }) : _originObjects = {...originObjects} {
    _restartWindow();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  final StickInfo origin;
  final Uint8List _originHeader;
  final UnlockedVault _vault;
  final VaultContents _contents;
  final VaultRepository _repo;
  final Duration window;

  /// Verschlüsselte Dateien des ersten Sticks (vorab gelesen, denn beim
  /// Abgleich steckt immer nur ein Stick).
  final Map<String, Uint8List> _originObjects;

  /// Objektdateien, die auf dem ersten Stick liegen.
  final Set<String> _originHave;

  /// Dateien des neueren zweiten Sticks, die dem ersten fehlen.
  final Map<String, Uint8List> _theirObjects = {};

  /// Zeit abgelaufen → sperren.
  final VoidCallback onTimeout;

  /// Für den Android-Auswahldialog: App verlässt kurz den Vordergrund.
  final void Function(bool active) onExternalActivity;

  SyncStep step = SyncStep.removeOrigin;
  StickInfo? other;
  String? message;
  int? ourVersion;
  int? theirVersion;
  int? theirCount;

  late DateTime _deadline;
  late final Timer _ticker;
  List<VaultEntry>? _theirEntries;
  VaultMeta? _theirMeta;
  bool _closed = false;

  /// Gesetzt, wenn der Backup-Stick beschrieben wurde: Der erste Stick
  /// vermerkt das Datum, sobald er wieder steckt.
  DateTime? backupDoneAt;

  Duration get remaining {
    final d = _deadline.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  void _restartWindow() => _deadline = DateTime.now().add(window);

  void _tick() {
    if (_closed) return;
    final waiting = switch (step) {
      SyncStep.working || SyncStep.otherNeedsAccess || SyncStep.confirmDirection => false,
      _ => true,
    };
    if (waiting && remaining == Duration.zero) {
      onTimeout();
      return;
    }
    notifyListeners();
  }

  void _go(SyncStep next, {String? msg}) {
    if (_closed) return;
    step = next;
    message = msg;
    notifyListeners();
  }

  /// Vom LockController bei jeder Stick-Änderung aufgerufen.
  void onStick(StickInfo? stick) {
    switch (step) {
      case SyncStep.removeOrigin:
        if (stick == null) {
          _restartWindow();
          _go(SyncStep.insertOther);
        }
      case SyncStep.insertOther:
        if (stick == null) return;
        if (stick == origin) {
          _go(SyncStep.removeOrigin, msg: 'Das ist derselbe Stick. Bitte den zweiten anstecken.');
          return;
        }
        other = stick;
        _checkOther();
      case SyncStep.reinsertOrigin:
        if (stick == origin) _writeBackToOrigin();
      case SyncStep.done:
      case SyncStep.failed:
        notifyListeners();
      case SyncStep.otherNeedsAccess:
      case SyncStep.confirmDirection:
      case SyncStep.working:
        if (stick == null) {
          _restartWindow();
          _go(SyncStep.insertOther, msg: 'Stick wurde abgezogen. Bitte erneut anstecken.');
        }
    }
  }

  Future<void> _checkOther() async {
    final o = other!;
    _go(SyncStep.working, msg: 'Zweiten Stick prüfen …');
    try {
      if (!await _repo.storage.hasAccess(o)) {
        _go(SyncStep.otherNeedsAccess);
        return;
      }
      final headerBytes = await _repo.storage.read(o, VaultRepository.headerPath);
      if (headerBytes != null) {
        final header = VaultHeader.parse(headerBytes);
        if (!listEquals(header.vaultId, _vault.vaultId)) {
          _go(
            SyncStep.failed,
            msg: 'Auf diesem Stick liegt ein anderer Minta-Tresor. Er wird nicht überschrieben.',
          );
          return;
        }
      }
      ourVersion = _contents.version;
      theirVersion = null;
      final indexBytes = await _repo.readIndex(o);
      if (indexBytes != null) {
        try {
          final theirs = await VaultIndexCodec.decode(_vault, indexBytes);
          theirVersion = theirs.version;
          theirCount = theirs.entries.length;
          _theirEntries = theirs.entries;
          _theirMeta = theirs.meta;
        } on Object {
          // Beschädigt → wird mit dem guten Stand überschrieben.
          theirVersion = null;
        }
      }
      if (theirVersion != null && theirVersion! > ourVersion!) {
        _go(SyncStep.confirmDirection);
      } else {
        await _writeOursToOther();
      }
    } on Object catch (e) {
      _go(SyncStep.failed, msg: 'Zweiter Stick konnte nicht gelesen werden: $e');
    }
  }

  /// Freigabe für den zweiten Stick (Android-Dialog).
  Future<AccessResult> requestOtherAccess() async {
    final o = other;
    if (o == null) return AccessResult.cancelled;
    onExternalActivity(true);
    try {
      final r = await _repo.storage.requestAccess(o);
      if (r == AccessResult.granted) await _checkOther();
      return r;
    } finally {
      onExternalActivity(false);
    }
  }

  /// Entscheidung bei neuerem zweiten Stick.
  Future<void> chooseTheirs(bool useTheirs) async {
    if (step != SyncStep.confirmDirection) return;
    if (useTheirs) {
      _go(SyncStep.working, msg: 'Dateien vom zweiten Stick lesen …');
      try {
        final o = other!;
        final theirRefs = _refs(_theirEntries!);
        for (final id in theirRefs.difference(_originHave)) {
          final b = await _repo.storage.read(o, VaultFiles.pathOf(id));
          if (b == null) throw StateError('Auf dem zweiten Stick fehlt eine Datei.');
          _theirObjects[id] = b;
        }
      } on Object catch (e) {
        _go(SyncStep.failed, msg: 'Lesen fehlgeschlagen: $e');
        return;
      }
      _restartWindow();
      _go(SyncStep.reinsertOrigin);
    } else {
      await _writeOursToOther();
    }
  }

  Future<void> _writeOursToOther() async {
    final o = other!;
    _go(SyncStep.working, msg: 'Wird auf den zweiten Stick geschrieben …');
    try {
      final version = _contents.version;
      // 1) Fehlende Dateien zuerst, dann Kopf und Index (absturzsicher).
      final have = await _objectIds(o);
      final need = _contents.referencedFiles;
      for (final id in need.difference(have)) {
        final b = _originObjects[id];
        if (b == null) throw StateError('Datei fehlt im Zwischenspeicher.');
        await _repo.storage.write(o, VaultFiles.pathOf(id), b);
      }
      await _repo.storage.write(o, VaultRepository.headerPath, _originHeader);
      final at = DateTime.now();
      final bytes = await VaultIndexCodec.encode(
        _vault,
        version,
        _contents.entries,
        meta: _contents.meta.withBackup(at, o.label),
      );
      await _repo.writeIndex(o, bytes);
      // Gegenprobe
      final back = await VaultIndexCodec.decode(_vault, (await _repo.readIndex(o))!);
      if (back.version != version) throw StateError('Gegenprobe fehlgeschlagen');
      // 2) Nicht mehr benutzte Dateien auf dem Backup entfernen.
      for (final id in have.difference(need)) {
        await _repo.storage.delete(o, VaultFiles.pathOf(id));
      }
      // Auf dem ersten Stick wird das Datum vermerkt, sobald er wieder steckt.
      backupDoneAt = at;
      _finish('Backup-Stick ist aktuell (Version $version, ${back.entries.length} Einträge).');
    } on Object catch (e) {
      _go(SyncStep.failed, msg: 'Schreiben fehlgeschlagen: $e');
    }
  }

  Future<void> _writeBackToOrigin() async {
    _go(SyncStep.working, msg: 'Neueren Stand auf den ersten Stick schreiben …');
    try {
      final version = theirVersion!;
      final entries = _theirEntries!;
      for (final MapEntry(key: id, value: b) in _theirObjects.entries) {
        await _repo.storage.write(origin, VaultFiles.pathOf(id), b);
      }
      final meta = (_theirMeta ?? const VaultMeta()).withBackup(DateTime.now(), other!.label);
      final bytes = await VaultIndexCodec.encode(_vault, version, entries, meta: meta);
      await _repo.writeIndex(origin, bytes);
      _contents.adoptSynced(version, entries, meta);
      for (final id in _originHave.difference(_refs(entries))) {
        await _repo.storage.delete(origin, VaultFiles.pathOf(id));
      }
      _finish('Beide Sticks sind aktuell (Version $version, ${entries.length} Einträge).');
    } on Object catch (e) {
      _go(SyncStep.failed, msg: 'Schreiben fehlgeschlagen: $e');
    }
  }

  /// Liest die verschlüsselten Dateien [wanted] vom Stick (für den Abgleich).
  static Future<({Map<String, Uint8List> objects, Set<String> have})> readObjects(
    VaultRepository repo,
    StickInfo stick,
    Set<String> wanted,
  ) async {
    final have = {
      for (final n in await repo.storage.list(stick, VaultFiles.dir)) ?VaultFiles.idOfName(n),
    };
    final objects = <String, Uint8List>{};
    for (final id in wanted.intersection(have)) {
      final b = await repo.storage.read(stick, VaultFiles.pathOf(id));
      if (b != null) objects[id] = b;
    }
    return (objects: objects, have: have);
  }

  static Set<String> _refs(List<VaultEntry> entries) => {
    for (final e in entries)
      for (final f in e.files) f.id,
  };

  Future<Set<String>> _objectIds(StickInfo s) async => {
    for (final n in await _repo.storage.list(s, VaultFiles.dir)) ?VaultFiles.idOfName(n),
  };

  void _finish(String msg) {
    _theirEntries = null;
    _originObjects.clear();
    _theirObjects.clear();
    _restartWindow();
    _go(SyncStep.done, msg: msg);
  }

  @override
  void dispose() {
    _closed = true;
    _ticker.cancel();
    _theirEntries = null;
    _originObjects.clear();
    _theirObjects.clear();
    super.dispose();
  }
}
