/// Art eines Eintrags. Weitere Arten (Karten, 2FA, Dokumente) folgen.
enum EntryKind { password, note }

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
  final DateTime created;
  final DateTime updated;

  VaultEntry copyWith({
    String? title,
    String? username,
    String? password,
    String? url,
    String? notes,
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
    updated: updated ?? this.updated,
  );

  /// Für die Suche: alles außer dem Passwort.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        username.toLowerCase().contains(q) ||
        url.toLowerCase().contains(q) ||
        notes.toLowerCase().contains(q);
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
    created: DateTime.parse(j['created']! as String),
    updated: DateTime.parse(j['updated']! as String),
  );
}
