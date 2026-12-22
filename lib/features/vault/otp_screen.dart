import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/otp/totp.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'entry_form_screen.dart';
import 'kinds.dart';
import 'qr_scanner_screen.dart';
import 'totp_view.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Reiter „2FA“: alle laufenden Codes auf einen Blick.
class OtpScreen extends StatelessWidget {
  const OtpScreen({super.key});

  Future<void> _scan(BuildContext context) async {
    final text = await Navigator.push<String>(
      VaultNav.fullContext(context),
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (text != null && context.mounted) _create(context, text);
  }

  Future<void> _enterKey(BuildContext context) async {
    final text = await showOtpKeyDialog(VaultNav.fullContext(context));
    if (text != null && context.mounted) _create(context, text);
  }

  void _create(BuildContext context, String text) {
    try {
      openNewEntry(context, EntryKind.totp, otp: TotpConfig.parse(text));
    } on FormatException catch (e) {
      showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return VaultPage(
      title: '2FA-Codes',
      child: ListenableBuilder(
        listenable: contents,
        builder: (context, _) {
          final all = contents.entries.where(EntryCategory.otp.contains).toList()
            ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              if (all.isEmpty)
                const EmptyState(
                  icon: MintaIcons.otp,
                  title: 'Noch keine 2FA-Codes',
                  body:
                      'Scanne den QR-Code einer Webseite. 2FA kannst du auch direkt bei einem '
                      'Passwort hinzufügen.',
                ),
              for (final (i, e) in all.indexed) ...[
                Enter(
                  index: i,
                  child: TotpListCard(entry: e, onOpen: () => openEntry(context, e)),
                ),
                const SizedBox(height: 12),
              ],
              DashedButton(
                label: 'QR-Code scannen',
                icon: MintaIcons.qr,
                onPressed: () => _scan(context),
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: () => _enterKey(context),
                  child: const Text('Schlüssel eingeben'),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tippen kopiert den Code · Zwischenablage wird nach 30 s geleert',
                textAlign: TextAlign.center,
                style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}
