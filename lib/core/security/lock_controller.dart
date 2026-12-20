import 'dart:async';

import 'package:flutter/widgets.dart';

import '../storage/stick_monitor.dart';
import '../vault/vault.dart';

enum VaultLockState {
  /// Kein Stick gesteckt.
  noStick,

  /// Stick da, Tresor gesperrt.
  locked,

  /// Tresor offen.
  unlocked,
}

/// Warum zuletzt gesperrt wurde – für eine kurze Meldung im UI.
enum LockReason { manual, stickRemoved, appLeft }

/// Zentrale Regel: Stick ab oder App verlassen → sofort sperren und den
/// Schlüssel im Speicher überschreiben. Keine Ausnahmen, kein Timer.
final class LockController extends ChangeNotifier with WidgetsBindingObserver {
  LockController(this._monitor) {
    _sub = _monitor.changes.listen(_onStick);
    WidgetsBinding.instance.addObserver(this);
  }

  final StickMonitor _monitor;
  late final StreamSubscription<StickInfo?> _sub;
  UnlockedVault? _vault;
  LockReason? lastReason;

  StickInfo? get stick => _monitor.current;
  UnlockedVault? get vault => _vault;

  VaultLockState get state {
    if (_monitor.current == null) return VaultLockState.noStick;
    return _vault == null ? VaultLockState.locked : VaultLockState.unlocked;
  }

  void unlocked(UnlockedVault vault) {
    if (_monitor.current == null) {
      vault.lock();
      return;
    }
    _vault = vault;
    lastReason = null;
    notifyListeners();
  }

  void lock([LockReason reason = LockReason.manual]) {
    final v = _vault;
    _vault = null;
    v?.lock();
    if (v != null) lastReason = reason;
    notifyListeners();
  }

  void _onStick(StickInfo? stick) {
    if (stick == null) {
      lock(LockReason.stickRemoved);
    } else {
      notifyListeners();
    }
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
    _vault?.lock();
    super.dispose();
  }
}
