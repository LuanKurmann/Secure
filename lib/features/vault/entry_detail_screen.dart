import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../setup/password_strength.dart';
import 'entry_form_screen.dart';
import 'totp_view.dart';
import 'widgets.dart';

/// Detail eines Eintrags. Liest live aus dem Tresor, damit Bearbeiten
/// sofort sichtbar ist.
class EntryDetailScreen extends StatefulWidget {
  const EntryDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends State<EntryDetailScreen> {
  bool _revealed = false;

  Future<void> _copy(String label, String value) async {
    await MintaScope.of(context).clipboard.copySecret(value);
    if (mounted) showToast(context, '$label kopiert · wird in 30 s gelöscht');
  }

  Future<void> _delete(VaultEntry entry) async {
    final c = MintaColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Eintrag löschen?'),
        content: Text('„${entry.title}“ wird vom Stick entfernt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: c.dangerText),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final contents = MintaScope.of(context).lock.contents;
    try {
      await contents?.delete(entry.id);
      if (!mounted) return;
      showToast(context, 'Gelöscht');
      Navigator.pop(context);
    } on Object catch (e) {
      if (mounted) showToast(context, 'Löschen fehlgeschlagen: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: contents,
      builder: (context, _) {
        final entry = contents.byId(widget.id);
        if (entry == null) return const Scaffold();
        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Bearbeiten',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EntryFormScreen(kind: entry.kind, existing: entry),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Löschen',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _delete(entry),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              Row(
                children: [
                  Hero(
                    tag: 'avatar-${entry.id}',
                    child: EntryAvatar(entry: entry, size: 56),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(entry.title, style: Theme.of(context).textTheme.headlineSmall),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ...switch (entry.kind) {
                EntryKind.password => _password(entry),
                EntryKind.note => _note(entry),
                EntryKind.totp => _totp(entry),
                EntryKind.card => _card(entry),
                EntryKind.identity => _identity(entry),
              },
              const SizedBox(height: 16),
              Text(
                'Geändert ${_date(entry.updated)} · erstellt ${_date(entry.created)}',
                style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _password(VaultEntry e) {
    final c = MintaColors.of(context);
    final strength = PasswordStrength.of(e.password);
    return [
      _Card(
        children: [
          if (e.username.isNotEmpty)
            _Row(
              label: 'Benutzer',
              value: e.username,
              trailing: _CopyButton(onPressed: () => _copy('Benutzername', e.username)),
            ),
          if (e.password.isNotEmpty)
            _Row(
              label: 'Passwort',
              value: _revealed ? e.password : '•' * 12,
              mono: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _revealed ? 'Verbergen' : 'Anzeigen',
                    icon: Icon(_revealed ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                    onPressed: () => setState(() => _revealed = !_revealed),
                  ),
                  _CopyButton(onPressed: () => _copy('Passwort', e.password)),
                ],
              ),
            ),
          if (e.url.isNotEmpty) _Row(label: 'Webseite', value: e.url),
        ],
      ),
      if (e.otp.isNotEmpty) ...[const SizedBox(height: 12), TotpCard(uri: e.otp)],
      if (e.password.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              strength.level >= 3 ? Icons.verified_rounded : Icons.warning_amber_rounded,
              size: 18,
              color: strength.level >= 3 ? c.mintStrong : c.warningText,
            ),
            const SizedBox(width: 8),
            Text(strength.label, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ],
        ),
      ],
      if (e.notes.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Card(
          children: [_Row(label: 'Notiz', value: e.notes)],
        ),
      ],
    ];
  }

  List<Widget> _note(VaultEntry e) => [
    _Card(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(e.notes, style: const TextStyle(fontSize: 16, height: 1.5)),
        ),
      ],
    ),
    const SizedBox(height: 8),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _copy('Notiz', e.notes),
        icon: const Icon(Icons.copy_rounded, size: 18),
        label: const Text('Kopieren'),
      ),
    ),
  ];

  List<Widget> _totp(VaultEntry e) => [
    TotpCard(uri: e.otp),
    if (e.username.isNotEmpty) ...[
      const SizedBox(height: 12),
      _Card(
        children: [
          _Row(
            label: 'Konto',
            value: e.username,
            trailing: _CopyButton(onPressed: () => _copy('Konto', e.username)),
          ),
        ],
      ),
    ],
    ..._notesCard(e),
  ];

  List<Widget> _card(VaultEntry e) {
    final number = e.field(F.number);
    return [
      GestureDetector(
        onTap: () => setState(() => _revealed = !_revealed),
        child: PaymentCardView(entry: e, revealed: _revealed),
      ),
      const SizedBox(height: 8),
      Center(
        child: Text(
          _revealed ? 'Tippen zum Verbergen' : 'Karte antippen zum Anzeigen',
          style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12),
        ),
      ),
      const SizedBox(height: 12),
      ..._expiryHint(e.field(F.expiry)),
      _Card(
        children: [
          if (number.isNotEmpty)
            _secretRow('Kartennummer', formatCardNumber(number), copyValue: digitsOnly(number)),
          if (e.field(F.holder).isNotEmpty) _plainRow('Inhaber', e.field(F.holder)),
          if (e.field(F.expiry).isNotEmpty) _plainRow('Gültig bis', e.field(F.expiry)),
          if (e.field(F.cvc).isNotEmpty) _secretRow('CVC', e.field(F.cvc)),
          if (e.field(F.pin).isNotEmpty) _secretRow('PIN', e.field(F.pin)),
        ],
      ),
      ..._notesCard(e),
    ];
  }

  List<Widget> _identity(VaultEntry e) => [
    ..._expiryHint(e.field(F.expiry)),
    _Card(
      children: [
        if (e.field(F.docType).isNotEmpty) _Row(label: 'Art', value: e.field(F.docType)),
        if (e.field(F.name).isNotEmpty) _plainRow('Name', e.field(F.name)),
        if (e.field(F.number).isNotEmpty) _secretRow('Ausweisnummer', e.field(F.number)),
        if (e.field(F.birth).isNotEmpty) _Row(label: 'Geburtsdatum', value: e.field(F.birth)),
        if (e.field(F.issued).isNotEmpty) _Row(label: 'Ausgestellt', value: e.field(F.issued)),
        if (e.field(F.expiry).isNotEmpty) _Row(label: 'Gültig bis', value: e.field(F.expiry)),
        if (e.field(F.authority).isNotEmpty) _Row(label: 'Behörde', value: e.field(F.authority)),
      ],
    ),
    ..._notesCard(e),
  ];

  List<Widget> _expiryHint(String expiry) {
    final c = MintaColors.of(context);
    final state = expiryState(expiry);
    if (state != ExpiryState.soon && state != ExpiryState.expired) return const [];
    final expired = state == ExpiryState.expired;
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: expired ? c.dangerBg : c.warningBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              expired ? Icons.event_busy_rounded : Icons.schedule_rounded,
              size: 20,
              color: expired ? c.dangerText : c.warningText,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                expired ? 'Abgelaufen' : 'Läuft bald ab ($expiry)',
                style: TextStyle(
                  color: expired ? c.dangerText : c.warningText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _plainRow(String label, String value) => _Row(
    label: label,
    value: value,
    trailing: _CopyButton(onPressed: () => _copy(label, value)),
  );

  Widget _secretRow(String label, String value, {String? copyValue}) => _Row(
    label: label,
    value: _revealed ? value : '•' * 8,
    mono: true,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: _revealed ? 'Verbergen' : 'Anzeigen',
          icon: Icon(_revealed ? Icons.visibility_off_rounded : Icons.visibility_rounded),
          onPressed: () => setState(() => _revealed = !_revealed),
        ),
        _CopyButton(onPressed: () => _copy(label, copyValue ?? value)),
      ],
    ),
  );

  List<Widget> _notesCard(VaultEntry e) => [
    if (e.notes.isNotEmpty) ...[
      const SizedBox(height: 16),
      _Card(
        children: [_Row(label: 'Notiz', value: e.notes)],
      ),
    ],
  ];

  static String _date(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year}, ${two(l.hour)}:${two(l.minute)}';
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, color: c.divider),
            child,
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.trailing, this.mono = false});

  final String label;
  final String value;
  final Widget? trailing;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    value,
                    key: ValueKey(value),
                    style: TextStyle(
                      fontSize: 16,
                      fontFamily: mono ? 'JetBrainsMono' : null,
                      fontWeight: mono ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      IconButton(tooltip: 'Kopieren', icon: const Icon(Icons.copy_rounded), onPressed: onPressed);
}

/// Zahlungskarte als Bild (Verlauf in Minta-Farben).
class PaymentCardView extends StatelessWidget {
  const PaymentCardView({super.key, required this.entry, required this.revealed});

  final VaultEntry entry;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final number = entry.field(F.number);
    final brand = CardBrand.of(number);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const fg = Colors.white;
    return AspectRatio(
      aspectRatio: 1.586, // ISO/IEC 7810 ID-1
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF0E5E52), Color(0xFF123A35)]
                : const [Color(0xFF18B89A), Color(0xFF0B6F62)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B6F62).withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: fg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                  ),
                  Text(
                    brand.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontStyle: FontStyle.italic,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                width: 40,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9D58C).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    number.isEmpty
                        ? '•••• •••• •••• ••••'
                        : (revealed ? formatCardNumber(number) : maskCardNumber(number)),
                    key: ValueKey(revealed),
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 22,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.field(F.holder).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, letterSpacing: 1),
                    ),
                  ),
                  if (entry.field(F.expiry).isNotEmpty)
                    Text(
                      entry.field(F.expiry),
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
