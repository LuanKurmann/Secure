import 'package:material_ui/material_ui.dart';

import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../theme/minta_theme.dart';
import '../../widgets/minta_ui.dart';
import 'kinds.dart';

/// Zahlungskarte (dunkel) oder Ausweis (weiss) als Bild.
class PaymentCardView extends StatelessWidget {
  const PaymentCardView({
    super.key,
    required this.entry,
    required this.revealed,
    this.height = 200,
  });

  final VaultEntry entry;
  final bool revealed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final identity = entry.kind == EntryKind.identity;
    final raw = entry.field(F.number);
    final fg = identity ? const Color(0xFF0E1512) : Colors.white;
    final sub = fg.withValues(alpha: 0.75);
    final String number;
    if (identity) {
      number = raw.isEmpty
          ? ''
          : revealed
          ? raw
          : maskIdNumber(raw);
    } else {
      number = raw.isEmpty
          ? '•••• •••• •••• ••••'
          : (revealed ? formatCardNumber(raw) : '•••• •••• ${maskCardNumber(raw)}');
    }
    final tag = identity
        ? (entry.field(F.docType).isEmpty ? 'AUSWEIS' : entry.field(F.docType).toUpperCase())
        : CardBrand.of(raw).label.toUpperCase();
    final expiry = expiryState(entry.field(F.expiry));
    final expiryColor = switch (expiry) {
      ExpiryState.expired => const Color(0xFFE5484D),
      ExpiryState.soon => const Color(0xFFE8A317),
      _ => sub,
    };
    return Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: identity ? c.idCard : c.payCard,
        border: identity ? Border.all(color: c.border) : null,
        boxShadow: const [
          BoxShadow(color: Color(0x260E1512), blurRadius: 30, offset: Offset(0, 14)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.title.isEmpty ? 'Ohne Titel' : entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 15),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sub, fontFamily: MintaFonts.mono, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 34),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 42,
              height: 30,
              decoration: BoxDecoration(color: c.mint, borderRadius: BorderRadius.circular(7)),
            ),
          ),
          const SizedBox(height: 34),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                number,
                key: ValueKey(number),
                style: TextStyle(
                  color: fg,
                  fontFamily: MintaFonts.mono,
                  fontSize: 18,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.field(identity ? F.name : F.holder).toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sub, fontSize: 12),
                ),
              ),
              if (entry.field(F.expiry).isNotEmpty)
                Text(entry.field(F.expiry), style: TextStyle(color: expiryColor, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Zeigt nur die letzten zwei Zeichen, und auch das erst bei langen Nummern.
String maskIdNumber(String s) {
  final t = s.replaceAll(' ', '');
  return t.length < 6 ? '••••••' : '•••• ••${t.substring(t.length - 2)}';
}

/// Notiz als eigene Karte.
class NoteTile extends StatelessWidget {
  const NoteTile({super.key, required this.entry, required this.onTap});

  final VaultEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final preview = entry.notes.split('\n').first;
    return MintaCard(
      onTap: onTap,
      radius: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            entry.title.isEmpty ? 'Ohne Titel' : entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          if (preview.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dokument oder Datei im Raster. Bewusst ohne Vorschaubild: Dafür müsste
/// Minta jede Datei schon in der Liste entschlüsseln.
class FileTile extends StatelessWidget {
  const FileTile({super.key, required this.entry, required this.onTap});

  final VaultEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final doc = entry.kind == EntryKind.document;
    final n = entry.files.length;
    final size = formatBytes(entry.files.fold(0, (a, f) => a + f.size));
    return MintaCard(
      onTap: onTap,
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ColoredBox(
              color: c.surfaceMuted,
              child: Stack(
                children: [
                  Center(
                    child: Icon(
                      doc
                          ? MintaIcons.document
                          : (n > 0 && entry.files.first.isImage
                                ? MintaIcons.photo
                                : MintaIcons.file),
                      size: 32,
                      color: c.accentText,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        doc ? 'SCAN' : fileBadge(entry),
                        style: TextStyle(
                          color: c.accentText,
                          fontFamily: MintaFonts.mono,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title.isEmpty ? 'Ohne Titel' : entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  doc
                      ? '${n == 1 ? '1 Seite' : '$n Seiten'} · $size'
                      : (n == 1 ? size : '$n Dateien · $size'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dateiendung in Grossbuchstaben („PDF“); bei mehreren Dateien die Anzahl.
String fileBadge(VaultEntry e) {
  if (e.files.length != 1) return '${e.files.length}×';
  final name = e.files.single.name;
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toUpperCase();
  return ext.isEmpty || ext.length > 5 ? 'DATEI' : ext;
}
