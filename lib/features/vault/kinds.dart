import 'package:material_ui/material_ui.dart';

import '../../core/vault/entry.dart';
import '../../theme/minta_icons.dart';
import '../setup/password_strength.dart';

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

  IconData get icon => switch (this) {
    EntryKind.password => MintaIcons.key,
    EntryKind.note => MintaIcons.note,
    EntryKind.totp => MintaIcons.otp,
    EntryKind.card => MintaIcons.card,
    EntryKind.identity => MintaIcons.idCard,
    EntryKind.document => MintaIcons.document,
    EntryKind.file => MintaIcons.folder,
  };
}

/// Eine Liste auf der Startseite (Kategorie).
final class EntryCategory {
  const EntryCategory({
    required this.label,
    required this.icon,
    required this.kinds,
    required this.emptyTitle,
    required this.addLabel,
    required this.one,
    required this.many,
    this.includeOtp = false,
  });

  final String label;
  final IconData icon;

  /// Arten, die hier angelegt werden können (erste = Standard).
  final List<EntryKind> kinds;
  final String emptyTitle;

  /// Text des Hinzufügen-Knopfs am Ende der Liste.
  final String addLabel;

  /// Zählwort, z. B. „Notiz“ / „Notizen“.
  final String one;
  final String many;

  String count(int n) => '$n ${n == 1 ? one : many}';

  /// Zeigt auch Passwörter mit 2FA.
  final bool includeOtp;

  bool contains(VaultEntry e) => kinds.contains(e.kind) || (includeOtp && e.otp.isNotEmpty);

  static const passwords = EntryCategory(
    label: 'Passwörter',
    icon: MintaIcons.key,
    kinds: [EntryKind.password],
    emptyTitle: 'Noch keine Passwörter',
    addLabel: 'Passwort hinzufügen',
    one: 'Eintrag',
    many: 'Einträge',
  );
  static const notes = EntryCategory(
    label: 'Notizen',
    icon: MintaIcons.note,
    kinds: [EntryKind.note],
    emptyTitle: 'Noch keine Notizen',
    addLabel: 'Notiz hinzufügen',
    one: 'Notiz',
    many: 'Notizen',
  );
  static const cards = EntryCategory(
    label: 'Karten & Ausweise',
    icon: MintaIcons.card,
    kinds: [EntryKind.card, EntryKind.identity],
    emptyTitle: 'Noch keine Karten oder Ausweise',
    addLabel: 'Karte oder Ausweis hinzufügen',
    one: 'Karte',
    many: 'Karten',
  );
  static const documents = EntryCategory(
    label: 'Dokumente',
    icon: MintaIcons.document,
    kinds: [EntryKind.document],
    emptyTitle: 'Noch keine Dokumente',
    addLabel: 'Dokument scannen',
    one: 'Dokument',
    many: 'Dokumente',
  );
  static const files = EntryCategory(
    label: 'Dateien',
    icon: MintaIcons.folder,
    kinds: [EntryKind.file],
    emptyTitle: 'Noch keine Dateien',
    addLabel: 'Datei importieren',
    one: 'Datei',
    many: 'Dateien',
  );
  static const otp = EntryCategory(
    label: '2FA-Codes',
    icon: MintaIcons.otp,
    kinds: [EntryKind.totp],
    emptyTitle: 'Noch keine 2FA-Codes',
    addLabel: 'QR-Code scannen',
    one: 'Konto',
    many: 'Konten',
    includeOtp: true,
  );
}

/// Passwort, das ersetzt werden sollte.
bool isWeak(VaultEntry e) =>
    e.kind == EntryKind.password &&
    e.password.isNotEmpty &&
    !PasswordStrength.of(e.password).acceptable;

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
