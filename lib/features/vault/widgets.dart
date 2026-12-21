import 'package:material_ui/material_ui.dart';

import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import 'entry_detail_screen.dart';
import 'entry_form_screen.dart';
import 'kinds.dart';
import 'totp_view.dart';

/// Rundes Symbol mit Anfangsbuchstabe (Passwort) bzw. Notiz-Icon.
class EntryAvatar extends StatelessWidget {
  const EntryAvatar({super.key, required this.entry, this.size = 44});

  final VaultEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final letter = entry.title.trim().isEmpty ? '?' : entry.title.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.mintTint, borderRadius: BorderRadius.circular(size * 0.3)),
      child: entry.kind != EntryKind.password
          ? Icon(entry.kind.icon, color: c.accentText, size: size * 0.5)
          : Text(
              letter,
              style: TextStyle(
                color: c.accentText,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.42,
                fontFamily: 'SpaceGrotesk',
              ),
            ),
    );
  }
}

class EntryTile extends StatelessWidget {
  const EntryTile({super.key, required this.entry, required this.onTap, this.showOtp = false});

  final VaultEntry entry;
  final VoidCallback onTap;

  /// Laufenden 2FA-Code rechts zeigen (2FA-Liste).
  final bool showOtp;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final subtitle = switch (entry.kind) {
      EntryKind.password => [
        entry.username,
        entry.displayHost,
      ].where((s) => s.isNotEmpty).join(' · '),
      EntryKind.note => entry.notes.split('\n').first,
      EntryKind.totp => entry.username,
      EntryKind.card => [
        CardBrand.of(entry.field(F.number)).label,
        if (entry.field(F.number).isNotEmpty) maskCardNumber(entry.field(F.number)),
      ].where((s) => s.isNotEmpty).join(' · '),
      EntryKind.identity => [
        entry.field(F.docType),
        entry.field(F.name),
      ].where((s) => s.isNotEmpty).join(' · '),
      EntryKind.document => entry.files.length == 1 ? '1 Seite' : '${entry.files.length} Seiten',
      EntryKind.file => [
        entry.files.length == 1 ? entry.files.single.name : '${entry.files.length} Dateien',
        formatBytes(entry.files.fold(0, (a, f) => a + f.size)),
      ].join(' · '),
    };
    final expiry = switch (entry.kind) {
      EntryKind.card || EntryKind.identity => expiryState(entry.field(F.expiry)),
      _ => ExpiryState.unknown,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Hero(
              tag: 'avatar-${entry.id}',
              child: EntryAvatar(entry: entry),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title.isEmpty ? 'Ohne Titel' : entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                ],
              ),
            ),
            if (expiry == ExpiryState.soon || expiry == ExpiryState.expired)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: expiry == ExpiryState.expired ? 'Abgelaufen' : 'Läuft bald ab',
                  child: Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: expiry == ExpiryState.expired ? c.dangerText : c.warningText,
                  ),
                ),
              ),
            if (showOtp && entry.otp.isNotEmpty)
              TotpInline(uri: entry.otp)
            else
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: c.mintTint, shape: BoxShape.circle),
            child: Icon(icon, color: c.accentText, size: 32),
          ),
          const SizedBox(height: 16),
          Text(title, style: text.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(body, style: text.bodyMedium, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Suchfeld im Minta-Stil (ohne Tastatur-Lernen).
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.controller, this.hint = 'Suchen'});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Leeren',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: controller.clear,
                ),
        ),
      ),
    );
  }
}

/// Kurze Meldung unten.
void showToast(BuildContext context, String message, {bool error = false}) {
  final c = MintaColors.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(color: error ? c.dangerText : c.onInverse)),
        backgroundColor: error ? c.dangerBg : c.inverse,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// Öffnet Neuanlage und danach direkt das Detail des neuen Eintrags.
Future<void> openNewEntry(BuildContext context, EntryKind kind) async {
  final id = await Navigator.push<String>(
    context,
    MaterialPageRoute(builder: (_) => EntryFormScreen(kind: kind)),
  );
  if (id != null && context.mounted) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => EntryDetailScreen(id: id)),
    );
  }
}

void openEntry(BuildContext context, VaultEntry entry) => Navigator.push<void>(
  context,
  MaterialPageRoute(builder: (_) => EntryDetailScreen(id: entry.id)),
);

/// Auswahl: was neu anlegen? [kinds] schränkt die Auswahl ein (Kategorie).
Future<void> showAddSheet(BuildContext context, {List<EntryKind>? kinds}) async {
  final options = kinds ?? EntryKind.values;
  final kind = await showModalBottomSheet<EntryKind>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in options)
              _AddOption(
                icon: k.icon,
                title: k.label,
                body: k.addHint,
                onTap: () => Navigator.pop(context, k),
              ),
          ],
        ),
      ),
    ),
  );
  if (kind != null && context.mounted) await openNewEntry(context, kind);
}

class _AddOption extends StatelessWidget {
  const _AddOption({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: c.mintTint, borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: c.accentText),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(body),
    );
  }
}
