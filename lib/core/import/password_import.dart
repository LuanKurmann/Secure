import 'dart:convert';
import 'dart:typed_data';

import '../otp/totp.dart';
import '../vault/entry.dart';
import 'csv.dart';

/// Ergebnis eines CSV-Imports (noch nicht gespeichert).
final class ImportPreview {
  const ImportPreview({
    required this.format,
    required this.entries,
    required this.duplicates,
    required this.skipped,
  });

  /// Erkannte Quelle, z. B. „Bitwarden“.
  final String format;

  /// Neue Einträge (Logins und Notizen).
  final List<VaultEntry> entries;

  /// Schon in Minta vorhanden (oder doppelt in der Datei) → übersprungen.
  final int duplicates;

  /// Zeilen ohne Inhalt oder mit nicht unterstützter Art (z. B. Karten aus Bitwarden).
  final int skipped;

  int get logins => entries.where((e) => e.kind == EntryKind.password).length;
  int get notes => entries.where((e) => e.kind == EntryKind.note).length;
  int get withOtp => entries.where((e) => e.otp.isNotEmpty).length;
}

/// Spaltennamen der bekannten Programme (klein geschrieben).
const _title = ['name', 'title', 'titel', 'account', 'item name', 'konto'];
const _url = ['login_uri', 'url', 'website', 'web site', 'uri', 'urls', 'adresse', 'webseite'];
const _user = [
  'login_username', 'username', 'user name', 'benutzername', 'benutzer', 'login', 'user', //
  'email', 'e-mail',
];
const _password = ['login_password', 'password', 'passwort', 'kennwort'];
const _notes = ['notes', 'note', 'notizen', 'notiz', 'extra', 'comments', 'kommentar'];
const _otp = [
  'login_totp', 'totp', 'otpauth', 'one-time password', 'otp', 'onetimepassword', //
  'one time password', '2fa',
];
const _type = ['type'];

/// Liest CSV-Bytes (UTF-8, notfalls Latin-1) aus Bitwarden, 1Password, KeePass(XC),
/// Chrome/Google, Firefox, Edge oder einer eigenen Tabelle mit passenden Spaltennamen.
///
/// Wirft [FormatException], wenn keine Passwort-Spalte gefunden wird.
ImportPreview previewCsvImport(
  Uint8List bytes, {
  required Iterable<VaultEntry> existing,
  required String Function() newId,
  DateTime? now,
}) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  final rows = parseCsv(text);
  if (rows.isEmpty) throw const FormatException('Die Datei ist leer.');
  final header = [for (final h in rows.first) h.trim().toLowerCase()];
  int col(List<String> names) {
    for (final n in names) {
      final i = header.indexOf(n);
      if (i >= 0) return i;
    }
    return -1;
  }

  final cTitle = col(_title);
  final cUrl = col(_url);
  final cUser = col(_user);
  final cPw = col(_password);
  final cNotes = col(_notes);
  final cOtp = col(_otp);
  final cType = col(_type);
  if (cPw < 0 && cNotes < 0) {
    throw const FormatException(
      'Keine Passwort-Spalte gefunden. Ist das ein Passwort-Export als CSV?',
    );
  }
  final format = _formatName(header);
  final at = (now ?? DateTime.now()).toUtc();

  final seen = {for (final e in existing) _key(e)};
  final out = <VaultEntry>[];
  var dup = 0;
  var skipped = 0;
  for (final r in rows.skip(1)) {
    String at_(int i) => i >= 0 && i < r.length ? r[i].trim() : '';
    final type = at_(cType).toLowerCase();
    final isNote = type == 'note' || type == 'securenote';
    if (type.isNotEmpty && type != 'login' && !isNote) {
      skipped++; // Bitwarden: card/identity sind im CSV ohne Felder
      continue;
    }
    final url = _firstUrl(at_(cUrl));
    final user = at_(cUser);
    // Passwörter nicht trimmen: Leerzeichen können dazugehören.
    final pw = cPw >= 0 && cPw < r.length ? r[cPw] : '';
    var notes = cNotes >= 0 && cNotes < r.length ? r[cNotes].trim() : '';
    var otp = '';
    final rawOtp = at_(cOtp);
    if (rawOtp.isNotEmpty) {
      try {
        otp = TotpConfig.parse(rawOtp).toUri();
      } on FormatException {
        // Nicht lesbar → nichts verlieren, in die Notiz.
        notes = [notes, '2FA: $rawOtp'].where((s) => s.isNotEmpty).join('\n\n');
      }
    }
    if (!isNote && user.isEmpty && pw.isEmpty && otp.isEmpty) {
      if (notes.isEmpty) {
        skipped++;
        continue;
      }
    }
    if (isNote && notes.isEmpty) {
      skipped++;
      continue;
    }
    var title = at_(cTitle);
    final probe = VaultEntry(
      id: '',
      kind: EntryKind.password,
      title: '',
      url: url,
      created: at,
      updated: at,
    );
    if (title.isEmpty) title = probe.displayHost;
    if (title.isEmpty) title = user.isEmpty ? 'Import' : user;
    final entry = VaultEntry(
      id: newId(),
      kind: isNote ? EntryKind.note : EntryKind.password,
      title: title,
      username: isNote ? '' : user,
      password: isNote ? '' : pw,
      url: isNote ? '' : url,
      notes: notes,
      otp: isNote ? '' : otp,
      created: at,
      updated: at,
    );
    if (!seen.add(_key(entry))) {
      dup++;
      continue;
    }
    out.add(entry);
  }
  return ImportPreview(format: format, entries: out, duplicates: dup, skipped: skipped);
}

/// Gleich = gleiche Art, Titel, Benutzer, Webseite (Domain) und Passwort bzw. Notiz.
String _key(VaultEntry e) => [
  e.kind.name,
  e.title.trim().toLowerCase(),
  e.username.trim().toLowerCase(),
  e.displayHost.toLowerCase(),
  e.kind == EntryKind.note ? e.notes.trim() : e.password,
].join('\u0000');

/// Bitwarden schreibt mehrere Adressen mit Komma getrennt.
String _firstUrl(String v) {
  final first = v.split(RegExp(r'[,\n]')).first.trim();
  return first;
}

String _formatName(List<String> h) {
  bool has(String c) => h.contains(c);
  if (has('login_uri') || has('login_password')) return 'Bitwarden';
  if (has('httprealm') || has('formactionorigin')) return 'Firefox';
  if (has('group') && has('title')) return 'KeePass';
  if (has('otpauth') || (has('title') && has('website'))) return '1Password';
  if (h.length >= 4 && h[0] == 'name' && h[1] == 'url' && h[2] == 'username') {
    return 'Chrome / Google';
  }
  return 'CSV';
}
