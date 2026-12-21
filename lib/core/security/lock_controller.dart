import 'dart:async';

import 'package:flutter/widgets.dart';

import '../storage/stick_monitor.dart';
import '../storage/stick_storage.dart';
import '../vault/backup_sync.dart';
import '../vault/vault.dart';
import '../vault/vault_contents.dart';
import '../vault/vault_repository.dart';

enum VaultLockState {
  /// Kein Stick gesteckt.
  noStick,

  /// Stick erkannt, wird geprüft.
  checking,

  /// Stick erkannt, Android braucht noch die Freigabe.
  needsAccess,

  /// Stick ohne Tresor → Einrichtung.
  needsSetup,

  /// Tresor vorhanden, gesperrt.
  locked,

  /// Tresor offen.
  unlocked,

  /// Tresor offen im Sync-Modus: Stick-Wechsel erlaubt (60-s-Fenster).
  syncing,
}

/// Warum zuletzt gesperrt wurde – für eine kurze Meldung im UI.
enum LockReason { manual, stickRemoved, appLeft, syncTimeout }

/// Zentrale Regel: Stick ab oder App verlassen → sofort sperren und den
/// Schlüssel im Speicher überschreiben. Keine Ausnahmen, kein Timer.
final class LockController extends ChangeNotifier with WidgetsBindingObserver {
  LockController(this._monitor, this.repository) {
    _sub = _monitor.changes.listen(_onStick);
    WidgetsBinding.instance.addObserver(this);
    if (_monitor.current != null) _resolve();
  }

  final StickMonitor _monitor;
  final VaultRepository repository;
  late final StreamSubscription<StickInfo?> _sub;
  UnlockedVault? _vault;
  VaultContents? _contents;
  BackupSync? _sync;
  bool _externalActivity = false;
  VaultLockState _state = VaultLockState.noStick;
  int _generation = 0;

  LockReason? lastReason;

  /// Fehler beim Prüfen des Sticks (z. B. Zugriff verloren).
  String? stickError;

  /// Dauer der letzten Schlüssel-Ableitung – Benchmark im Test-Build.
  Duration? lastKdfDuration;

  StickInfo? get stick => _monitor.current;
  UnlockedVault? get vault => _vault;

  /// Einträge des offenen Tresors (nur im Zustand `unlocked`).
  VaultContents? get contents => _contents;

  /// Laufender Abgleich (nur im Zustand `syncing`).
  BackupSync? get sync => _sync;

  VaultLockState get state {
    if (_sync != null) return VaultLockState.syncing;
    return _monitor.current == null ? VaultLockState.noStick : _state;
  }

  /// Führt [action] aus, während Minta kurz einen Android-Dialog zeigt
  /// (Datei-Auswahl). Solange sperrt das Verlassen der App nicht; der Stick
  /// sperrt weiterhin sofort beim Abziehen.
  Future<T> whileExternal<T>(Future<T> Function() action) async {
    _externalActivity = true;
    try {
      return await action();
    } finally {
      _externalActivity = false;
    }
  }

  /// Sync-Modus starten: Ab jetzt sperrt Abziehen 60 s lang nicht.
  Future<void> startSync() async {
    final s = stick;
    final v = _vault;
    final c = _contents;
    if (s == null || v == null || c == null || _sync != null) return;
    final header = await repository.storage.read(s, VaultRepository.headerPath);
    if (header == null || _vault != v) return;
    // Verschlüsselte Dateien vorab lesen: beim Abgleich steckt nur ein Stick.
    final pre = await BackupSync.readObjects(repository, s, c.referencedFiles);
    if (_vault != v) return;
    _sync = BackupSync(
      originObjects: pre.objects,
      originHave: pre.have,
      origin: s,
      originHeader: header,
      vault: v,
      contents: c,
      repo: repository,
      onTimeout: () => lock(LockReason.syncTimeout),
      onExternalActivity: (active) => _externalActivity = active,
    )..addListener(notifyListeners);
    notifyListeners();
  }

  /// Sync-Modus beenden. Steckt der erste Stick, geht es entsperrt weiter,
  /// sonst wird gesperrt.
  void endSync() {
    final sync = _sync;
    if (sync == null) return;
    _disposeSync();
    if (stick == sync.origin && _vault != null) {
      _state = VaultLockState.unlocked;
      notifyListeners();
      final at = sync.backupDoneAt;
      if (at != null) {
        // Fehler hier sind nicht schlimm: Dann erinnert Minta später erneut ans Backup.
        unawaited(_contents?.recordBackup(at, sync.other?.label ?? '').catchError((Object _) {}));
      }
    } else {
      lock(LockReason.manual);
    }
  }

  void _disposeSync() {
    final sync = _sync;
    _sync = null;
    _externalActivity = false;
    sync?.removeListener(notifyListeners);
    sync?.dispose();
  }

  /// Android: Dateiauswahl öffnen und den Stick freigeben lassen.
  Future<AccessResult> requestAccess() async {
    final s = stick;
    if (s == null) return AccessResult.cancelled;
    final result = await repository.storage.requestAccess(s);
    if (result == AccessResult.granted) await _resolve();
    return result;
  }

  void unlocked(UnlockedVault vault, VaultContents contents, {Duration? kdfDuration}) {
    if (_monitor.current == null) {
      contents.close();
      vault.lock();
      return;
    }
    _vault = vault;
    _contents = contents;
    _state = VaultLockState.unlocked;
    lastReason = null;
    if (kdfDuration != null) lastKdfDuration = kdfDuration;
    notifyListeners();
  }

  void lock([LockReason reason = LockReason.manual]) {
    _disposeSync();
    final v = _vault;
    _vault = null;
    _contents?.close();
    _contents = null;
    v?.lock();
    if (v != null) {
      lastReason = reason;
      if (_state == VaultLockState.unlocked) _state = VaultLockState.locked;
    }
    notifyListeners();
  }

  void _onStick(StickInfo? stick) {
    final sync = _sync;
    if (sync != null) {
      sync.onStick(stick);
      // Fertig und erster Stick wieder da → einfach weiterarbeiten.
      if (sync.step == SyncStep.done && stick == sync.origin) endSync();
      notifyListeners();
      return;
    }
    if (stick == null) {
      _generation++;
      _state = VaultLockState.noStick;
      lock(LockReason.stickRemoved);
    } else if (_vault == null) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final s = stick;
    if (s == null) return;
    final gen = ++_generation;
    _state = VaultLockState.checking;
    stickError = null;
    notifyListeners();

    VaultLockState next;
    try {
      if (!await repository.storage.hasAccess(s)) {
        next = VaultLockState.needsAccess;
      } else {
        next = await repository.hasVault(s) ? VaultLockState.locked : VaultLockState.needsSetup;
      }
    } on Exception catch (e) {
      stickError = '$e';
      next = VaultLockState.needsAccess;
    }
    // Veraltet (Stick gewechselt) oder inzwischen entsperrt → nichts ändern.
    if (gen != _generation || stick != s || _vault != null) return;
    _state = next;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      // Ausnahme: ein von Minta selbst geöffneter Android-Dialog
      // (Stick-Freigabe, Datei auswählen/speichern).
      if (_externalActivity) return;
      if (_vault != null) lock(LockReason.appLeft);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub.cancel();
    _disposeSync();
    _contents?.close();
    _vault?.lock();
    super.dispose();
  }
}
