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
  VaultContents._(this._vault, this._repo, this._stick, this._version, List<VaultEntry> entries)
    : _entries = entries;

  final UnlockedVault _vault;
  final VaultRepository _repo;
  final StickInfo _stick;
  int _version;
  List<VaultEntry> _entries;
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
    return VaultContents._(vault, repo, stick, index.version, index.entries);
  }

  /// Neueste zuerst.
  List<VaultEntry> get entries => List.unmodifiable(_entries);

  List<VaultEntry> ofKind(EntryKind kind) => _entries.where((e) => e.kind == kind).toList();

  VaultEntry? byId(String id) => _entries.where((e) => e.id == id).firstOrNull;

  int get version => _version;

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

  /// Änderung anwenden → speichern → erst dann übernehmen. Schlägt das
  /// Schreiben fehl, bleibt alles wie vorher und der Fehler geht an den Aufrufer.
  Future<void> _commit(void Function(List<VaultEntry>) change) {
    final done = Completer<void>();
    _queue = _queue.then((_) async {
      try {
        if (_closed) throw StateError('Tresor ist gesperrt.');
        final next = [..._entries];
        change(next);
        final version = _version + 1;
        final bytes = await VaultIndexCodec.encode(_vault, version, next);
        await _repo.writeIndex(_stick, bytes);
        if (_closed) return done.complete();
        _entries = next;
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
  void adoptSynced(int version, List<VaultEntry> entries) {
    if (_closed) return;
    _entries = [...entries];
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
