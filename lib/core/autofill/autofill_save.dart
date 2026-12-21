import '../vault/entry.dart';
import 'autofill_match.dart';
import 'autofill_port.dart';

/// Was Minta mit einem neu eingetippten Login tun kann.
final class SavePlan {
  const SavePlan({required this.candidates, required this.preferred, required this.alreadySaved});

  /// Bestehende Logins, deren Passwort ersetzt werden könnte.
  final List<VaultEntry> candidates;

  /// Vorauswahl: gleicher Benutzer auf der gleichen Seite/App, sonst `null` (= neu).
  final VaultEntry? preferred;

  /// Genau dieser Login (Seite, Benutzer, Passwort) steht schon im Tresor.
  final VaultEntry? alreadySaved;
}

SavePlan planSave(
  Iterable<VaultEntry> entries,
  AutofillRequest request, {
  required String username,
  required String password,
}) {
  final user = username.trim().toLowerCase();
  final sure = <VaultEntry>[];
  final maybe = <VaultEntry>[];
  for (final e in entries) {
    if (e.kind != EntryKind.password) continue;
    final sameUser = e.username.trim().toLowerCase() == user;
    switch (matchLevel(e, request)) {
      case MatchLevel.sure:
        sure.add(e);
      // Nur ähnlicher Name: bloss als Kandidat, wenn auch der Benutzer stimmt.
      case MatchLevel.maybe when sameUser && user.isNotEmpty:
        maybe.add(e);
      case _:
    }
  }
  VaultEntry? find(bool Function(VaultEntry) test) {
    for (final e in sure) {
      if (test(e)) return e;
    }
    return null;
  }

  final same = find((e) => e.username.trim().toLowerCase() == user && e.password == password);
  final preferred = find((e) => e.username.trim().toLowerCase() == user);
  return SavePlan(candidates: [...sure, ...maybe], preferred: preferred, alreadySaved: same);
}

/// Titel für einen neuen Eintrag: Domain im Browser, sonst Name der App.
String suggestedTitle(AutofillRequest r) {
  if (r.isBrowser) {
    final d = registrableDomain(r.webDomain);
    return d.isNotEmpty ? d : r.displayName;
  }
  return r.appLabel.isNotEmpty ? r.appLabel : r.packageName;
}

/// Neuer Login aus der Anfrage. Webseite nur aus Browsern (siehe
/// [AutofillRequest.trustedDomain]); Apps werden auf Wunsch verknüpft.
VaultEntry newLoginFrom(
  AutofillRequest r, {
  required String id,
  required String title,
  required String username,
  required String password,
  required bool linkApp,
  required DateTime now,
}) {
  final domain = r.trustedDomain;
  return VaultEntry(
    id: id,
    kind: EntryKind.password,
    title: title.trim().isEmpty ? suggestedTitle(r) : title.trim(),
    username: username.trim(),
    password: password,
    url: domain.isEmpty ? '' : 'https://$domain',
    apps: linkApp && !r.isBrowser ? [r.packageName] : const [],
    created: now,
    updated: now,
  );
}

/// Bestehenden Login mit dem neuen Passwort aktualisieren.
VaultEntry updatedLogin(
  VaultEntry e,
  AutofillRequest r, {
  required String username,
  required String password,
  required bool linkApp,
  required DateTime now,
}) {
  final link = linkApp && !r.isBrowser && !e.apps.contains(r.packageName);
  return e.copyWith(
    username: username.trim().isEmpty ? e.username : username.trim(),
    password: password,
    apps: link ? [...e.apps, r.packageName] : e.apps,
    updated: now,
  );
}
