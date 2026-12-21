import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/otp/totp.dart';
import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../setup/password_strength.dart';
import 'generator_sheet.dart';
import 'kinds.dart';
import 'qr_scanner_screen.dart';
import 'totp_view.dart';
import 'widgets.dart';

/// Neu anlegen oder bearbeiten – für alle Eintragsarten.
class EntryFormScreen extends StatefulWidget {
  const EntryFormScreen({super.key, required this.kind, this.existing, this.initialOtp});

  final EntryKind kind;
  final VaultEntry? existing;

  /// Vorbelegung, z. B. direkt nach dem Scannen.
  final TotpConfig? initialOtp;

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _user = TextEditingController(text: widget.existing?.username);
  late final _pw = TextEditingController(text: widget.existing?.password);
  late final _url = TextEditingController(text: widget.existing?.url);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late final Map<String, TextEditingController> _f = {
    for (final k in [
      F.holder, F.number, F.expiry, F.cvc, F.pin, //
      F.docType, F.name, F.birth, F.issued, F.authority,
    ])
      k: TextEditingController(text: widget.existing?.field(k)),
  };
  late String _otp = widget.existing?.otp ?? '';
  bool _obscure = true;
  bool _saving = false;

  EntryKind get _kind => widget.kind;

  @override
  void initState() {
    super.initState();
    // Beim Bearbeiten verdeckt starten, beim Neuanlegen sichtbar tippen.
    _obscure = widget.existing != null;
    if (widget.initialOtp case final cfg?) _applyOtp(cfg);
    if (_kind == EntryKind.card) {
      _f[F.number]!.text = formatCardNumber(_f[F.number]!.text);
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _user, _pw, _url, _notes, ..._f.values]) {
      c
        ..clear()
        ..dispose();
    }
    _otp = '';
    super.dispose();
  }

  void _applyOtp(TotpConfig cfg) {
    _otp = cfg.toUri();
    if (_title.text.trim().isEmpty && cfg.issuer.isNotEmpty) _title.text = cfg.issuer;
    if (_user.text.trim().isEmpty && cfg.account.isNotEmpty) _user.text = cfg.account;
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showToast(context, 'Bitte einen Titel eingeben.', error: true);
      return;
    }
    if (_kind == EntryKind.totp && _otp.isEmpty) {
      showToast(context, 'Bitte den QR-Code scannen oder den Schlüssel eingeben.', error: true);
      return;
    }
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return;
    final now = DateTime.now();
    final base =
        widget.existing ??
        VaultEntry(id: VaultContents.newId(), kind: _kind, title: '', created: now, updated: now);
    final fields = <String, String>{
      for (final e in _f.entries)
        if (e.value.text.trim().isNotEmpty)
          e.key: e.key == F.number && _kind == EntryKind.card
              ? digitsOnly(e.value.text)
              : e.value.text.trim(),
    };
    final entry = base.copyWith(
      title: _title.text.trim(),
      username: _user.text.trim(),
      password: _pw.text,
      url: _url.text.trim(),
      notes: _notes.text,
      otp: _otp,
      fields: fields,
      updated: now,
    );
    setState(() => _saving = true);
    try {
      await contents.upsert(entry);
      if (!mounted) return;
      showToast(context, 'Verschlüsselt gespeichert');
      Navigator.pop(context, entry.id);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Speichern fehlgeschlagen: $e', error: true);
    }
  }

  Future<void> _generate() async {
    final value = await showGeneratorSheet(context);
    if (value != null) {
      setState(() {
        _pw.text = value;
        _obscure = false;
      });
    }
  }

  Future<void> _scan() async {
    final text = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (text == null || !mounted) return;
    _takeOtp(text);
  }

  Future<void> _enterKey() async {
    final text = await showOtpKeyDialog(context);
    if (text != null && mounted) _takeOtp(text);
  }

  void _takeOtp(String text) {
    try {
      final cfg = TotpConfig.parse(text);
      setState(() => _applyOtp(cfg));
      showToast(context, '2FA hinzugefügt');
    } on FormatException catch (e) {
      showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? _kind.newTitle : 'Bearbeiten'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _saving
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  )
                : TextButton(onPressed: _save, child: const Text('Speichern')),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _field(
              _title,
              switch (_kind) {
                EntryKind.totp => 'Dienst (z. B. Bank, GitHub)',
                EntryKind.card => 'Name der Karte (z. B. Visa Bank)',
                EntryKind.identity => 'Titel (z. B. Meine ID)',
                _ => 'Titel',
              },
              icon: Icons.title_rounded,
              autofocus: isNew && widget.initialOtp == null,
            ),
            ...switch (_kind) {
              EntryKind.password => [
                _field(
                  _user,
                  'Benutzername oder E-Mail',
                  icon: Icons.person_rounded,
                  keyboard: TextInputType.emailAddress,
                ),
                _passwordField(),
                _field(_url, 'Webseite', icon: Icons.link_rounded, keyboard: TextInputType.url),
                _otpSection(optional: true),
              ],
              EntryKind.note => const <Widget>[],
              EntryKind.totp => [
                _field(
                  _user,
                  'Konto (optional)',
                  icon: Icons.person_rounded,
                  keyboard: TextInputType.emailAddress,
                ),
                _otpSection(optional: false),
              ],
              EntryKind.card => _cardFields(),
              EntryKind.identity => _identityFields(),
            },
            _field(
              _notes,
              _kind == EntryKind.note ? 'Notiz' : 'Notiz (optional)',
              icon: _kind == EntryKind.note ? null : Icons.notes_rounded,
              lines: _kind == EntryKind.note ? 12 : 4,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cardFields() {
    final c = MintaColors.of(context);
    final number = _f[F.number]!;
    return [
      _field(_f[F.holder]!, 'Karteninhaber', icon: Icons.person_rounded),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ListenableBuilder(
          listenable: number,
          builder: (context, _) {
            final digits = digitsOnly(number.text);
            final brand = CardBrand.of(digits);
            final bad = digits.length >= 12 && !luhnValid(digits);
            return TextField(
              controller: number,
              keyboardType: TextInputType.number,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              inputFormatters: [_CardNumberFormatter()],
              style: const TextStyle(fontFamily: 'JetBrainsMono'),
              decoration: InputDecoration(
                labelText: 'Kartennummer',
                prefixIcon: const Icon(Icons.credit_card_rounded),
                helperText: bad
                    ? 'Prüfziffer stimmt nicht – Tippfehler?'
                    : (brand.label.isEmpty ? null : brand.label),
                helperStyle: TextStyle(color: bad ? c.warningText : c.textMuted),
              ),
            );
          },
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(
              _f[F.expiry]!,
              'Gültig bis',
              hint: 'MM/JJ',
              keyboard: TextInputType.datetime,
              formatters: [_ExpiryFormatter()],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: _field(_f[F.cvc]!, 'CVC', keyboard: TextInputType.number, secret: true)),
        ],
      ),
      _field(_f[F.pin]!, 'PIN (optional)', keyboard: TextInputType.number, secret: true),
    ];
  }

  List<Widget> _identityFields() {
    final type = _f[F.docType]!;
    return [
      _field(type, 'Art', icon: Icons.badge_rounded),
      ListenableBuilder(
        listenable: type,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in identityTypes)
                ChoiceChip(
                  label: Text(t),
                  selected: type.text == t,
                  onSelected: (_) => type.text = t,
                ),
            ],
          ),
        ),
      ),
      _field(_f[F.name]!, 'Name', icon: Icons.person_rounded),
      _field(_f[F.number]!, 'Ausweisnummer', icon: Icons.numbers_rounded),
      Row(
        children: [
          Expanded(
            child: _field(
              _f[F.birth]!,
              'Geburtsdatum',
              hint: 'TT.MM.JJJJ',
              keyboard: TextInputType.datetime,
              formatters: [_DateFormatter()],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              _f[F.expiry]!,
              'Gültig bis',
              hint: 'TT.MM.JJJJ',
              keyboard: TextInputType.datetime,
              formatters: [_DateFormatter()],
            ),
          ),
        ],
      ),
      _field(
        _f[F.issued]!,
        'Ausgestellt am (optional)',
        keyboard: TextInputType.datetime,
        formatters: [_DateFormatter()],
      ),
      _field(
        _f[F.authority]!,
        'Behörde / Aussteller (optional)',
        icon: Icons.account_balance_rounded,
      ),
    ];
  }

  Widget _otpSection({required bool optional}) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        alignment: Alignment.topCenter,
        child: _otp.isEmpty
            ? Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.timer_rounded, color: c.accentText),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            optional ? '2FA-Code (optional)' : '2FA-Schlüssel',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Wähle auf der Webseite „Authenticator-App einrichten“ und scanne den '
                      'QR-Code. Minta zeigt dann die Codes an.',
                      style: TextStyle(color: c.textMuted, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _scan,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('QR-Code scannen'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _enterKey, child: const Text('Schlüssel eingeben')),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TotpCard(uri: _otp),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _otp = ''),
                      style: TextButton.styleFrom(foregroundColor: c.dangerText),
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
                      label: const Text('2FA entfernen'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    IconData? icon,
    TextInputType? keyboard,
    int lines = 1,
    bool autofocus = false,
    bool secret = false,
    String? hint,
    List<TextInputFormatter>? formatters,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
        minLines: lines > 1 ? 3 : 1,
        maxLines: lines,
        obscureText: secret && _obscure,
        autocorrect: lines > 1,
        enableSuggestions: lines > 1,
        enableIMEPersonalizedLearning: false,
        inputFormatters: formatters,
        style: secret ? const TextStyle(fontFamily: 'JetBrainsMono') : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: lines > 1,
          prefixIcon: icon == null ? null : Icon(icon),
          suffixIcon: secret
              ? IconButton(
                  tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
                  icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => _obscure = !_obscure),
                )
              : null,
        ),
      ),
    );
  }

  Widget _passwordField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ListenableBuilder(
        listenable: _pw,
        builder: (context, _) {
          final strength = PasswordStrength.of(_pw.text);
          return TextField(
            controller: _pw,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            keyboardType: TextInputType.visiblePassword,
            style: const TextStyle(fontFamily: 'JetBrainsMono'),
            decoration: InputDecoration(
              labelText: 'Passwort',
              helperText: _pw.text.isEmpty ? null : strength.label,
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
                    icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  IconButton(
                    tooltip: 'Erzeugen',
                    icon: const Icon(Icons.auto_awesome_rounded),
                    onPressed: _generate,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Schlüssel von Hand: Base32-Text oder ganze `otpauth://`-Adresse.
Future<String?> showOtpKeyDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    useRootNavigator: false,
    builder: (context) => AlertDialog(
      title: const Text('Schlüssel eingeben'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Die Webseite zeigt unter dem QR-Code meist einen Text wie „JBSW Y3DP EHPK 3PXP“.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontFamily: 'JetBrainsMono'),
            decoration: const InputDecoration(labelText: 'Schlüssel'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Übernehmen'),
        ),
      ],
    ),
  ).whenComplete(() {
    controller.clear();
    // Erst nach der Schließ-Animation freigeben.
    Future<void>.delayed(const Duration(seconds: 1), controller.dispose);
  });
}

/// Gruppiert Kartennummern beim Tippen (`4111 1111 …`).
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = digitsOnly(newValue.text);
    if (digits.length > 19) digits = digits.substring(0, 19);
    final text = formatCardNumber(digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// `1228` → `12/28`.
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = digitsOnly(newValue.text);
    if (d.length > 4) d = d.substring(0, 4);
    final deleting = newValue.text.length < oldValue.text.length;
    final text = d.length > 2 || (d.length == 2 && !deleting)
        ? '${d.substring(0, 2)}/${d.substring(2)}'
        : d;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// `01022030` → `01.02.2030`.
class _DateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = digitsOnly(newValue.text);
    if (d.length > 8) d = d.substring(0, 8);
    final deleting = newValue.text.length < oldValue.text.length;
    final sb = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 2 || i == 4) sb.write('.');
      sb.write(d[i]);
    }
    if (!deleting && (d.length == 2 || d.length == 4)) sb.write('.');
    final text = sb.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
