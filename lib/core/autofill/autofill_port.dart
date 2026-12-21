import 'package:flutter/services.dart';

/// Was eine fremde App ausgefüllt haben möchte.
final class AutofillRequest {
  const AutofillRequest({
    required this.packageName,
    this.webDomain = '',
    this.appLabel = '',
    this.hasUsername = true,
    this.hasPassword = true,
    this.isSave = false,
    this.saveUsername = '',
  });

  /// Android-Paket der anfragenden App, z. B. `com.android.chrome`.
  final String packageName;

  /// Domain der Webseite – nur bei Browsern verlässlich, siehe [isBrowser].
  final String webDomain;

  /// Name der App, falls Android ihn verrät.
  final String appLabel;
  final bool hasUsername;
  final bool hasPassword;

  /// `true`: Die App hat einen neu eingetippten Login gemeldet, der in Minta
  /// gespeichert werden soll (statt etwas auszufüllen).
  final bool isSave;

  /// Benutzername des zu speichernden Logins (das Passwort kommt erst nach
  /// dem Entsperren über [AutofillPort.saveData]).
  final String saveUsername;

  /// Bekannte Browser: Nur bei ihnen ist [webDomain] vertrauenswürdig.
  /// Jede andere App kann eine beliebige Domain vorgeben (Phishing).
  bool get isBrowser => browsers.contains(packageName);

  /// Für die Zuordnung relevante Domain (leer, wenn nicht vertrauenswürdig).
  String get trustedDomain => isBrowser ? webDomain : '';

  String get displayName => appLabel.isNotEmpty ? appLabel : packageName;

  static const browsers = {
    'com.android.chrome',
    'com.chrome.beta',
    'com.chrome.dev',
    'com.chrome.canary',
    'org.chromium.chrome',
    'org.mozilla.firefox',
    'org.mozilla.firefox_beta',
    'org.mozilla.fenix',
    'org.mozilla.focus',
    'org.mozilla.klar',
    'com.brave.browser',
    'com.microsoft.emmx',
    'com.sec.android.app.sbrowser',
    'com.duckduckgo.mobile.android',
    'com.vivaldi.browser',
    'com.opera.browser',
    'app.vanadium.browser',
    'org.torproject.torbrowser',
  };
}

/// Status des Autofill-Dienstes in den Android-Einstellungen.
enum AutofillStatus { unsupported, off, on }

abstract interface class AutofillPort {
  /// Die laufende Anfrage – nur im Autofill-Dialog, sonst `null`.
  Future<AutofillRequest?> request();

  /// Füllt aus und schliesst den Dialog. `false`, wenn nichts passte.
  Future<bool> fill({required String username, required String password});

  /// Schliesst den Dialog ohne Ausfüllen.
  Future<void> cancel();

  /// Nur im Speichermodus und nur einmal: der neu eingetippte Login.
  Future<({String username, String password})?> saveData();

  Future<AutofillStatus> status();

  /// Öffnet die Android-Einstellung „Autofill-Dienst“.
  Future<bool> enable();
}

final class AndroidAutofillPort implements AutofillPort {
  static const _channel = MethodChannel('minta/autofill');

  @override
  Future<AutofillRequest?> request() async {
    final m = await _channel.invokeMapMethod<String, Object?>('request');
    if (m == null || m['package'] == null) return null;
    return AutofillRequest(
      packageName: m['package']! as String,
      webDomain: (m['domain'] as String?) ?? '',
      appLabel: (m['label'] as String?) ?? '',
      hasUsername: (m['hasUser'] as bool?) ?? false,
      hasPassword: (m['hasPassword'] as bool?) ?? false,
      isSave: m['mode'] == 'save',
      saveUsername: (m['saveUser'] as String?) ?? '',
    );
  }

  @override
  Future<({String username, String password})?> saveData() async {
    final m = await _channel.invokeMapMethod<String, Object?>('saveData');
    if (m == null) return null;
    return (username: (m['username'] as String?) ?? '', password: (m['password'] as String?) ?? '');
  }

  @override
  Future<bool> fill({required String username, required String password}) async =>
      await _channel.invokeMethod<bool>('fill', {'username': username, 'password': password}) ??
      false;

  @override
  Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  @override
  Future<AutofillStatus> status() async {
    try {
      return switch (await _channel.invokeMethod<String>('status')) {
        'on' => AutofillStatus.on,
        'off' => AutofillStatus.off,
        _ => AutofillStatus.unsupported,
      };
    } on MissingPluginException {
      return AutofillStatus.unsupported;
    }
  }

  @override
  Future<bool> enable() async => await _channel.invokeMethod<bool>('enable') ?? false;
}

/// Für Tests und Desktop.
final class FakeAutofillPort implements AutofillPort {
  FakeAutofillPort({this.pending, this.current = AutofillStatus.unsupported, this.toSave});

  AutofillRequest? pending;
  ({String username, String password})? toSave;
  AutofillStatus current;
  ({String username, String password})? filled;
  bool cancelled = false;
  int enableCalls = 0;

  @override
  Future<AutofillRequest?> request() async => pending;

  @override
  Future<bool> fill({required String username, required String password}) async {
    filled = (username: username, password: password);
    return true;
  }

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  Future<({String username, String password})?> saveData() async {
    final d = toSave;
    toSave = null;
    return d;
  }

  @override
  Future<AutofillStatus> status() async => current;

  @override
  Future<bool> enable() async {
    enableCalls++;
    return true;
  }
}
