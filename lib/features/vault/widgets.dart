import 'package:material_ui/material_ui.dart';

import '../../core/otp/totp.dart';
import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import '../setup/password_strength.dart';
import 'entry_detail_screen.dart';
import 'entry_form_screen.dart';
import 'kinds.dart';
import 'vault_nav.dart';

/// Anfangsbuchstabe (Passwort) bzw. Symbol der Art.
class EntryAvatar extends StatelessWidget {
  const EntryAvatar({super.key, required this.entry, this.size = 42});

  final VaultEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    if (entry.kind != EntryKind.password) {
      return IconBox(entry.kind.icon, size: size, radius: size * 0.31);
    }
    final title = entry.title.trim();
    // Eigenes Material: Beim Hero-Flug liegt das Symbol ohne Seite im Overlay.
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.mintTint,
          borderRadius: BorderRadius.circular(size * 0.31),
        ),
        child: Text(
          title.isEmpty ? '?' : title.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: c.accentText,
            fontWeight: FontWeight.w600,
            fontSize: size * 0.4,
            fontFamily: 'SpaceGrotesk',
          ),
        ),
      ),
    );
  }
}

/// Kurzbeschreibung unter dem Titel – nie geheime Inhalte.
String entrySubtitle(VaultEntry entry) => switch (entry.kind) {
  EntryKind.password => [entry.username, entry.displayHost].where((s) => s.isNotEmpty).join(' · '),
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

/// Zeile für gemischte Listen (Suche, Startseite): Symbol und „Art · Detail“.
class EntryRow extends StatelessWidget {
  const EntryRow({super.key, required this.entry, required this.onTap, this.muted = false});

  final VaultEntry entry;
  final VoidCallback onTap;

  /// Graues statt mintfarbenes Symbol.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    // Notiz-Inhalte nur in der Notizliste, nicht auf Startseite und Suche.
    // „Ausweis · Ausweis“ vermeiden.
    final detail = entry.kind == EntryKind.note
        ? ''
        : entrySubtitle(entry).replaceFirst(RegExp('^${entry.kind.label} · '), '');
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconBox(
                entry.kind.icon,
                size: 38,
                radius: 12,
                color: muted ? c.textSecondary : null,
                background: muted ? c.surfaceMuted : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _TitleAndDetail(
                  title: entry.title,
                  detail: detail.isEmpty ? entry.kind.label : '${entry.kind.label} · $detail',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zeile in Passwort-Listen: Avatar, Konto und Punkt für die Stärke.
class EntryTile extends StatelessWidget {
  const EntryTile({super.key, required this.entry, required this.onTap});

  final VaultEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrength.of(entry.password);
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Hero(
                tag: 'avatar-${entry.id}',
                child: EntryAvatar(entry: entry),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _TitleAndDetail(title: entry.title, detail: entrySubtitle(entry)),
              ),
              if (entry.kind == EntryKind.password && strength.level > 0)
                Semantics(
                  label: 'Stärke: ${strength.short}',
                  child: Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(left: 12),
                    decoration: BoxDecoration(
                      color: MintaColors.strength(strength.level),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleAndDetail extends StatelessWidget {
  const _TitleAndDetail({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title.isEmpty ? 'Ohne Titel' : title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
      if (detail.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12.5),
        ),
      ],
    ],
  );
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
          Text(
            body,
            style: text.bodyMedium?.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Suchfeld im Minta-Stil (ohne Tastatur-Lernen).
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    this.hint = 'Suchen',
    this.accent = false,
  });

  final TextEditingController controller;
  final String hint;

  /// Mint-Rand wie im Reiter „Suche“.
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return TextField(
      controller: controller,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(MintaIcons.search, size: 20),
        enabledBorder: accent
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: c.mintStrong, width: 1.5),
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Leeren',
                  icon: const Icon(MintaIcons.close),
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
        content: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: error ? c.dangerText : c.mintStrong,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: error ? c.dangerText : c.onInverse, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: error ? c.dangerBg : c.inverse,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// Öffnet Neuanlage (über der Leiste) und danach das Detail des neuen Eintrags.
Future<void> openNewEntry(BuildContext context, EntryKind kind, {TotpConfig? otp}) async {
  final id = await Navigator.push<String>(
    VaultNav.fullContext(context),
    MaterialPageRoute(
      builder: (_) => EntryFormScreen(kind: kind, initialOtp: otp),
    ),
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
  final options = kinds ?? _addOrder;
  final kind = await showModalBottomSheet<EntryKind>(
    context: VaultNav.fullContext(context),
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Neu hinzufügen',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 22),
                  ),
                ),
                SquareButton(
                  icon: MintaIcons.close,
                  tooltip: 'Schliessen',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, box) {
                final width = (box.maxWidth - 20) / 3;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (i, k) in options.indexed)
                      SizedBox(
                        width: width.floorToDouble(),
                        child: Enter(
                          index: i,
                          child: _AddOption(kind: k, onTap: () => Navigator.pop(context, k)),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
  if (kind != null && context.mounted) await openNewEntry(context, kind);
}

const _addOrder = [
  EntryKind.password,
  EntryKind.note,
  EntryKind.card,
  EntryKind.identity,
  EntryKind.document,
  EntryKind.file,
  EntryKind.totp,
];

class _AddOption extends StatelessWidget {
  const _AddOption({required this.kind, required this.onTap});

  final EntryKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return TapScale(
      child: Material(
        color: c.background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Column(
              children: [
                IconBox(kind == EntryKind.document ? MintaIcons.scan : kind.icon),
                const SizedBox(height: 9),
                Text(
                  kind.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
