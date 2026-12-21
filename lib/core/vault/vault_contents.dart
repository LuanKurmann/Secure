import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../storage/stick_monitor.dart';
import 'entry.dart';
import 'vault.dart';
import 'vault_files.dart';
import 'vault_index.dart';
import 'vault_repository.dart';

/// Einträge des offenen Tresors. Jede Änderung wird sofort (verschlüsselt)
/// auf den Stick geschrieben – erst danach gilt sie.
final class VaultContents extends ChangeNotifier {
  VaultContents._(
    this._vault,
    this._repo,
    this._stick,
    this._version,
    List<VaultEntry> entries, [
    this._meta = const VaultMeta(),
  ]) : _entries = entries;

  final UnlockedVault _vault;
  final VaultRepository _repo;
  final StickInfo _stick;
  int _version;
  List<VaultEntry> _entries;
  VaultMeta _meta;
  Future<void> _queue = Future.value();
  bool _closed = false;

  /// Lädt den Index vom Stick (fehlt er, ist der Tresor leer).
  static Future<VaultContents> load(
    UnlockedVault vault,
    VaultRepository repo,
    StickInfo stick,
  ) async {
    final bytes = await repo.readIndex(stick);
    if (bytes == null) return VaultContents._(vault, repo, stick, 0, []);
    final index = await VaultIndexCodec.decode(vault, bytes);
    return VaultContents._(vault, repo, stick, index.version, index.entries, index.meta);
  }

  /// Neueste zuerst.
  List<VaultEntry> get entries => List.unmodifiable(_entries);

  List<VaultEntry> ofKind(EntryKind kind) => _entries.where((e) => e.kind == kind).toList();

  VaultEntry? byId(String id) => _entries.where((e) => e.id == id).firstOrNull;

  int get version => _version;

  /// Backup-Datum usw.
  VaultMeta get meta => _meta;

  /// Nach einem Abgleich: Datum des Backups festhalten (neue Index-Version).
  Future<void> recordBackup(DateTime at, String stick) =>
      _commit((_) {}, meta: _meta.withBackup(at, stick));

  static String newId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Verschlüsselte Dateien dieses Tresors.
  late final files = VaultFiles(_vault, _repo, _stick);

  /// Speichert; Dateien, die der Eintrag nicht mehr hat, werden danach gelöscht.
  Future<void> upsert(VaultEntry entry) async {
    final before = byId(entry.id)?.files ?? const <FileRef>[];
    await _commit((list) {
      final i = list.indexWhere((e) => e.id == entry.id);
      if (i >= 0) list.removeAt(i);
      list.insert(0, entry);
    });
    final keep = {for (final f in entry.files) f.id};
    await files.remove(before.map((f) => f.id).where((id) => !keep.contains(id)));
  }

  /// Viele neue Einträge auf einmal (Import): eine einzige neue Index-Version.
  Future<void> insertAll(List<VaultEntry> entries) => _commit((list) => list.insertAll(0, entries));

  /// Erst aus dem Index, dann die Dateien (stürzt es dazwischen ab, bleiben
  /// nur verwaiste, verschlüsselte Objekte zurück).
  Future<void> delete(String id) async {
    final gone = byId(id)?.files ?? const <FileRef>[];
    await _commit((list) => list.removeWhere((e) => e.id == id));
    await files.remove(gone.map((f) => f.id));
  }

  /// Alle Objekt-IDs, auf die der Index verweist.
  Set<String> get referencedFiles => {
    for (final e in _entries)
      for (final f in e.files) f.id,
  };

  /// Prüft den Stick: Index lesbar und aktuell, jede verschlüsselte Datei
  /// vorhanden und unverändert (AEAD), dazu verwaiste Dateien und Reste.
  Future<StickReport> check({void Function(int done, int total)? onProgress}) async {
    final storage = _repo.storage;
    var indexOk = false;
    var bytes = 0;
    final header = await storage.read(_stick, VaultRepository.headerPath);
    bytes += header?.length ?? 0;
    final raw = await _repo.readIndex(_stick);
    if (raw != null) {
      bytes += raw.length;
      try {
        final idx = await VaultIndexCodec.decode(_vault, raw);
        indexOk = idx.version == _version;
      } on Object {
        indexOk = false;
      }
    } else {
      indexOk = _version == 0;
    }

    final names = await storage.list(_stick, VaultFiles.dir);
    final present = {for (final n in names) ?VaultFiles.idOfName(n)};
    final refs = [
      for (final e in _entries)
        for (final f in e.files) (entry: e, file: f),
    ];
    final missing = <({VaultEntry entry, FileRef file})>[];
    final damaged = <({VaultEntry entry, FileRef file})>[];
    for (final (i, r) in refs.indexed) {
      if (_closed) throw StateError('Tresor ist gesperrt.');
      onProgress?.call(i, refs.length);
      final data = present.contains(r.file.id)
          ? await storage.read(_stick, VaultFiles.pathOf(r.file.id))
          : null;
      if (data == null) {
        missing.add(r);
        continue;
      }
      bytes += data.length;
      try {
        final plain = await VaultFiles.open(_vault, r.file.id, data);
        if (plain.length != r.file.size) damaged.add(r);
        plain.fillRange(0, plain.length, 0);
      } on Object {
        damaged.add(r);
      }
    }
    onProgress?.call(refs.length, refs.length);
    final referenced = referencedFiles;
    return StickReport(
      indexOk: indexOk,
      checked: refs.length,
      missing: missing,
      damaged: damaged,
      orphans: present.difference(referenced),
      leftovers: [
        for (final n in names)
          if (n.endsWith('.tmp')) '${VaultFiles.dir}/$n',
        for (final n in await storage.list(_stick, 'MINTA'))
          if (n.endsWith('.tmp')) 'MINTA/$n',
      ],
      mintaBytes: bytes,
    );
  }

  /// Entfernt verwaiste Dateien und Reste aus [report]. Liefert die Anzahl.
  Future<int> cleanUp(StickReport report) async {
    final referenced = referencedFiles;
    var n = 0;
    for (final id in report.orphans) {
      if (referenced.contains(id)) continue; // inzwischen wieder benutzt
      await _repo.storage.delete(_stick, VaultFiles.pathOf(id));
      n++;
    }
    for (final p in report.leftovers) {
      await _repo.storage.delete(_stick, p);
      n++;
    }
    return n;
  }

  /// Änderung anwenden → speichern → erst dann übernehmen. Schlägt das
  /// Schreiben fehl, bleibt alles wie vorher und der Fehler geht an den Aufrufer.
  Future<void> _commit(void Function(List<VaultEntry>) change, {VaultMeta? meta}) {
    final done = Completer<void>();
    _queue = _queue.then((_) async {
      try {
        if (_closed) throw StateError('Tresor ist gesperrt.');
        final next = [..._entries];
        change(next);
        final version = _version + 1;
        final nextMeta = meta ?? _meta;
        final bytes = await VaultIndexCodec.encode(_vault, version, next, meta: nextMeta);
        await _repo.writeIndex(_stick, bytes);
        if (_closed) return done.complete();
        _entries = next;
        _meta = nextMeta;
        _version = version;
        notifyListeners();
        done.complete();
      } on Object catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  /// Nach einem Abgleich: Stand des anderen Sticks übernehmen, nachdem er
  /// bereits auf den eigenen Stick geschrieben wurde.
  void adoptSynced(int version, List<VaultEntry> entries, VaultMeta meta) {
    if (_closed) return;
    _entries = [...entries];
    _meta = meta;
    _version = version;
    notifyListeners();
  }

  /// Beim Sperren: alle Referenzen auf Klartexte fallen lassen.
  void close() {
    _closed = true;
    _entries = const [];
    notifyListeners();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

/// Ergebnis von [VaultContents.check].
final class StickReport {
  const StickReport({
    required this.indexOk,
    required this.checked,
    required this.missing,
    required this.damaged,
    required this.orphans,
    required this.leftovers,
    required this.mintaBytes,
  });

  /// Index auf dem Stick entspricht dem offenen Stand.
  final bool indexOk;

  /// Anzahl geprüfter verschlüsselter Dateien.
  final int checked;
  final List<({VaultEntry entry, FileRef file})> missing;
  final List<({VaultEntry entry, FileRef file})> damaged;

  /// Verschlüsselte Dateien, auf die kein Eintrag mehr verweist.
  final Set<String> orphans;

  /// Halbfertige `.tmp`-Dateien (z. B. nach Abziehen beim Schreiben).
  final List<String> leftovers;

  /// Von Minta belegter Platz (Kopf, Index, geprüfte Dateien).
  final int mintaBytes;

  bool get ok => indexOk && missing.isEmpty && damaged.isEmpty;
  int get junk => orphans.length + leftovers.length;
}
