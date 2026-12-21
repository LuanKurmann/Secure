import 'package:material_ui/material_ui.dart';

import '../../core/vault/entry.dart';

/// Anzeige-Infos je Eintragsart.
extension KindInfo on EntryKind {
  String get label => switch (this) {
    EntryKind.password => 'Passwort',
    EntryKind.note => 'Notiz',
    EntryKind.totp => '2FA-Code',
    EntryKind.card => 'Karte',
    EntryKind.identity => 'Ausweis',
    EntryKind.document => 'Dokument',
    EntryKind.file => 'Datei',
  };

  String get newTitle => switch (this) {
    EntryKind.password => 'Neues Passwort',
    EntryKind.note => 'Neue Notiz',
    EntryKind.totp => 'Neuer 2FA-Code',
    EntryKind.card => 'Neue Karte',
    EntryKind.identity => 'Neuer Ausweis',
    EntryKind.document => 'Neues Dokument',
    EntryKind.file => 'Neue Datei',
  };

  String get addHint => switch (this) {
    EntryKind.password => 'Login mit Benutzer, Passwort und Webseite',
    EntryKind.note => 'Geheimer Text, z. B. WLAN, PINs, Codes',
    EntryKind.totp => 'Einmal-Codes per QR-Code oder Schlüssel',
    EntryKind.card => 'Kredit-, Debit- oder Kundenkarte',
    EntryKind.identity => 'ID, Pass, Führerausweis, Versicherung',
    EntryKind.document => 'Papier scannen – mehrseitig, gerade gezogen',
    EntryKind.file => 'PDF, Foto oder andere Datei vom Handy',
  };

  IconData get icon => switch (this) {
    EntryKind.password => Icons.key_rounded,
    EntryKind.note => Icons.sticky_note_2_rounded,
    EntryKind.totp => Icons.timer_rounded,
    EntryKind.card => Icons.credit_card_rounded,
    EntryKind.identity => Icons.badge_rounded,
    EntryKind.document => Icons.document_scanner_rounded,
    EntryKind.file => Icons.attach_file_rounded,
  };
}

/// Eine Liste auf der Startseite (Kategorie).
final class EntryCategory {
  const EntryCategory({
    required this.label,
    required this.icon,
    required this.kinds,
    required this.emptyTitle,
    this.includeOtp = false,
  });

  final String label;
  final IconData icon;

  /// Arten, die hier angelegt werden können (erste = Standard).
  final List<EntryKind> kinds;
  final String emptyTitle;

  /// Zeigt auch Passwörter mit 2FA.
  final bool includeOtp;

  bool contains(VaultEntry e) => kinds.contains(e.kind) || (includeOtp && e.otp.isNotEmpty);

  static const passwords = EntryCategory(
    label: 'Passwörter',
    icon: Icons.key_rounded,
    kinds: [EntryKind.password],
    emptyTitle: 'Noch keine Passwörter',
  );
  static const notes = EntryCategory(
    label: 'Notizen',
    icon: Icons.sticky_note_2_rounded,
    kinds: [EntryKind.note],
    emptyTitle: 'Noch keine Notizen',
  );
  static const cards = EntryCategory(
    label: 'Karten & Ausweise',
    icon: Icons.credit_card_rounded,
    kinds: [EntryKind.card, EntryKind.identity],
    emptyTitle: 'Noch keine Karten oder Ausweise',
  );
  static const documents = EntryCategory(
    label: 'Dokumente',
    icon: Icons.description_rounded,
    kinds: [EntryKind.document],
    emptyTitle: 'Noch keine Dokumente',
  );
  static const files = EntryCategory(
    label: 'Dateien',
    icon: Icons.folder_rounded,
    kinds: [EntryKind.file],
    emptyTitle: 'Noch keine Dateien',
  );
  static const otp = EntryCategory(
    label: '2FA',
    icon: Icons.timer_rounded,
    kinds: [EntryKind.totp],
    emptyTitle: 'Noch keine 2FA-Codes',
    includeOtp: true,
  );
}

/// `1536000` → `1,5 MB`.
String formatBytes(int n) {
  if (n < 1024) return '$n B';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(0)} KB';
  if (n < 1024 * 1024 * 1024) {
    return '${(n / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }
  final gb = n / 1024 / 1024 / 1024;
  return '${gb.toStringAsFixed(gb < 10 ? 1 : 0).replaceAll('.', ',')} GB';
}
