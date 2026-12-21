import '../vault/entry.dart';
import 'autofill_port.dart';

/// Wie gut ein Eintrag zur Anfrage passt.
enum MatchLevel {
  /// Mit dieser App verknüpft oder gleiche Domain im Browser.
  sure,

  /// Nur der Name ähnelt sich – vor dem Ausfüllen nachfragen.
  maybe,

  /// Kein Hinweis.
  none,
}

final class AutofillMatches {
  const AutofillMatches(this.sure, this.maybe, this.others);

  final List<VaultEntry> sure;
  final List<VaultEntry> maybe;
  final List<VaultEntry> others;
}

/// Ordnet die Logins des Tresors der Anfrage zu.
///
/// Sicherheitsregel: Eine Domain zählt nur aus einem bekannten Browser.
/// Bei Apps zählt nur eine Verknüpfung, die der Nutzer selbst bestätigt hat;
/// Namensähnlichkeit ergibt höchstens „vielleicht“ (mit Rückfrage).
AutofillMatches matchEntries(Iterable<VaultEntry> entries, AutofillRequest request) {
  final sure = <VaultEntry>[];
  final maybe = <VaultEntry>[];
  final others = <VaultEntry>[];
  for (final e in entries) {
    if (e.kind != EntryKind.password) continue;
    if (e.username.isEmpty && e.password.isEmpty) continue;
    switch (matchLevel(e, request)) {
      case MatchLevel.sure:
        sure.add(e);
      case MatchLevel.maybe:
        maybe.add(e);
      case MatchLevel.none:
        others.add(e);
    }
  }
  int byTitle(VaultEntry a, VaultEntry b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return AutofillMatches(sure..sort(byTitle), maybe..sort(byTitle), others..sort(byTitle));
}

MatchLevel matchLevel(VaultEntry e, AutofillRequest request) {
  final domain = request.trustedDomain;
  if (domain.isNotEmpty) {
    final host = e.displayHost.toLowerCase();
    if (host.isNotEmpty && sameSite(host, domain.toLowerCase())) return MatchLevel.sure;
  } else if (!request.isBrowser && e.apps.contains(request.packageName)) {
    return MatchLevel.sure;
  }
  return _looksSimilar(e, request) ? MatchLevel.maybe : MatchLevel.none;
}

/// Gleiche registrierbare Domain, z. B. `login.bank.ch` ~ `bank.ch`.
bool sameSite(String a, String b) {
  final ra = registrableDomain(a);
  return ra.isNotEmpty && ra == registrableDomain(b);
}

/// Vereinfachte „eTLD+1“: letzte zwei Teile, bei `co.uk` & Co. drei.
String registrableDomain(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('www.')) h = h.substring(4);
  if (h.endsWith('.')) h = h.substring(0, h.length - 1);
  final parts = h.split('.').where((p) => p.isNotEmpty).toList();
  if (parts.length < 2) return h;
  final take =
      parts.length >= 3 && parts.last.length == 2 && _secondLevel.contains(parts[parts.length - 2])
      ? 3
      : 2;
  return parts.sublist(parts.length - take).join('.');
}

const _secondLevel = {'co', 'com', 'org', 'net', 'gov', 'ac', 'edu', 'or', 'ne', 'go'};

/// Wörter, die in Paketnamen und Domains nichts aussagen.
const _noise = {
  'com',
  'org',
  'net',
  'android',
  'app',
  'apps',
  'mobile',
  'client',
  'www',
  'login',
  'de',
  'ch',
  'at',
  'uk',
  'co',
  'io',
  'dev',
  'the',
  'my',
  'google',
  'id',
  'web',
};

Set<String> _tokens(String s) => s
    .toLowerCase()
    .split(RegExp('[^a-z0-9]+'))
    .where((t) => t.length >= 3 && !_noise.contains(t))
    .toSet();

bool _looksSimilar(VaultEntry e, AutofillRequest r) {
  final want = {
    ..._tokens(r.isBrowser ? r.webDomain : r.packageName),
    ..._tokens(r.isBrowser ? '' : r.appLabel),
  };
  if (want.isEmpty) return false;
  final have = {..._tokens(e.title), ..._tokens(e.displayHost)};
  return want.any(have.contains);
}
