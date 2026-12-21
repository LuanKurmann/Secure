import 'vault_files.dart';

/// Art eines Eintrags.
enum EntryKind { password, note, totp, card, identity, document, file }

/// Feldnamen für Karten und Ausweise (in [VaultEntry.fields]).
abstract final class F {
  // Karte
  static const holder = 'holder';
  static const number = 'number';
  static const expiry = 'expiry'; // MM/JJ bei Karten, TT.MM.JJJJ bei Ausweisen
  static const cvc = 'cvc';
  static const pin = 'pin';
  // Ausweis
  static const docType = 'type';
  static const name = 'name';
  static const birth = 'birth';
  static const issued = 'issued';
  static const authority = 'authority';

  /// Werden nie durchsucht und verdeckt angezeigt.
  static const secret = {number, cvc, pin};
}

/// Ein Tresor-Eintrag. Unveränderlich – Änderungen erzeugen eine Kopie.
///
/// Grenze (ehrlich): Dart-Strings lassen sich nicht gezielt überschreiben.
/// Klartexte bleiben im Speicher, bis der GC sie entfernt. Gegenmittel:
/// Sperren verwirft alle Referenzen sofort; der Rust-Kern (M2) hält
/// Geheimnisse später in überschreibbarem Speicher.
final class VaultEntry {
  const VaultEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.created,
    required this.updated,
    this.username = '',
    this.password = '',
    this.url = '',
    this.notes = '',
    this.otp = '',
    this.fields = const {},
    this.files = const [],
    this.apps = const [],
  });

  /// 128 Bit zufällig, hex.
  final String id;
  final EntryKind kind;
  final String title;
  final String username;
  final String password;
  final String url;

  /// Bei Notizen der Inhalt, bei Passwörtern eine Zusatznotiz.
  final String notes;

  /// 2FA als `otpauth://totp/...` (bei 2FA-Einträgen und optional bei Passwörtern).
  final String otp;

  /// Zusatzfelder für Karten und Ausweise, siehe [F].
  final Map<String, String> fields;

  /// Verschlüsselte Dateien: Seiten eines Scans (Bilder) oder Anhänge.
  final List<FileRef> files;

  /// Android-Apps (Paketnamen), für die der Nutzer diesen Login bestätigt hat.
  final List<String> apps;
  final DateTime created;
  final DateTime updated;

  VaultEntry copyWith({
    String? title,
    String? username,
    String? password,
    String? url,
    String? notes,
    String? otp,
    Map<String, String>? fields,
    List<FileRef>? files,
    List<String>? apps,
    DateTime? updated,
  }) => VaultEntry(
    id: id,
    kind: kind,
    created: created,
    title: title ?? this.title,
    username: username ?? this.username,
    password: password ?? this.password,
    url: url ?? this.url,
    notes: notes ?? this.notes,
    otp: otp ?? this.otp,
    fields: fields ?? this.fields,
    files: files ?? this.files,
    apps: apps ?? this.apps,
    updated: updated ?? this.updated,
  );

  String field(String key) => fields[key] ?? '';

  /// Für die Suche: alles außer Geheimnissen (Passwort, 2FA, Nummern, PIN),
  /// inklusive erkanntem Text gescannter Seiten.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    bool has(String v) => v.toLowerCase().contains(q);
    return has(title) ||
        has(username) ||
        has(url) ||
        has(notes) ||
        fields.entries.any((f) => !F.secret.contains(f.key) && has(f.value)) ||
        files.any((f) => has(f.name) || has(f.text ?? ''));
  }

  /// Domain für die Anzeige, z. B. `bank.ch` aus `https://www.bank.ch/login`.
  String get displayHost {
    final raw = url.trim();
    if (raw.isEmpty) return '';
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    final host = uri?.host ?? raw;
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    if (username.isNotEmpty) 'user': username,
    if (password.isNotEmpty) 'pw': password,
    if (url.isNotEmpty) 'url': url,
    if (notes.isNotEmpty) 'notes': notes,
    if (otp.isNotEmpty) 'otp': otp,
    if (fields.isNotEmpty)
      'f': {
        for (final f in fields.entries)
          if (f.value.isNotEmpty) f.key: f.value,
      },
    if (files.isNotEmpty) 'files': [for (final f in files) f.toJson()],
    if (apps.isNotEmpty) 'apps': apps,
    'created': created.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
  };

  factory VaultEntry.fromJson(Map<String, Object?> j) => VaultEntry(
    id: j['id']! as String,
    kind: EntryKind.values.byName(j['kind']! as String),
    title: j['title']! as String,
    username: j['user'] as String? ?? '',
    password: j['pw'] as String? ?? '',
    url: j['url'] as String? ?? '',
    notes: j['notes'] as String? ?? '',
    otp: j['otp'] as String? ?? '',
    fields: {
      for (final f in ((j['f'] as Map<String, Object?>?) ?? const {}).entries)
        f.key: f.value! as String,
    },
    files: [
      for (final f in (j['files'] as List<Object?>?) ?? const [])
        FileRef.fromJson(f! as Map<String, Object?>),
    ],
    apps: [for (final a in (j['apps'] as List<Object?>?) ?? const []) a! as String],
    created: DateTime.parse(j['created']! as String),
    updated: DateTime.parse(j['updated']! as String),
  );
}
