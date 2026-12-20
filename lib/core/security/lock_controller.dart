import 'dart:async';

import 'package:flutter/widgets.dart';

import '../storage/stick_monitor.dart';
import '../storage/stick_storage.dart';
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
}

/// Warum zuletzt gesperrt wurde – für eine kurze Meldung im UI.
enum LockReason { manual, stickRemoved, appLeft }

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
  VaultLockState get state => _monitor.current == null ? VaultLockState.noStick : _state;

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
      if (_vault != null) lock(LockReason.appLeft);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub.cancel();
    _contents?.close();
    _vault?.lock();
    super.dispose();
  }
}
