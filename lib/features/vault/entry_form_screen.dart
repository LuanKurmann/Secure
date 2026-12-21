import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/otp/totp.dart';
import '../../core/vault/card_info.dart';
import '../../core/files/file_port.dart';
import '../../core/vault/entry.dart';
import '../../core/vault/vault_files.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../setup/password_strength.dart';
import '../scan/crop_screen.dart';
import '../scan/scan_jobs.dart';
import '../scan/scan_screen.dart';
import 'attachments.dart';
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
  late final List<Attachment> _attachments = [
    for (final f in widget.existing?.files ?? const []) StoredAttachment(f),
  ];
  final _cache = DecryptedCache();

  /// Laufende Texterkennung je neuer Seite (startet sofort beim Hinzufügen).
  final _ocr = <NewAttachment, Future<String?>>{};
  final _ocrDone = <NewAttachment>{};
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
    if (_kind == EntryKind.document && widget.existing == null) {
      final n = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      _title.text = 'Scan ${two(n.day)}.${two(n.month)}.${n.year}';
      // Neues Dokument: gleich mit dem Scannen anfangen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scanPages();
      });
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
    for (final a in _attachments) {
      if (a is NewAttachment) a.wipe();
    }
    _cache.wipe();
    super.dispose();
  }

  void _applyOtp(TotpConfig cfg) {
    _otp = cfg.toUri();
    if (_title.text.trim().isEmpty && cfg.issuer.isNotEmpty) _title.text = cfg.issuer;
    if (_user.text.trim().isEmpty && cfg.account.isNotEmpty) _user.text = cfg.account;
  }

  Future<void> _save() async {
    if (_kind == EntryKind.file && _title.text.trim().isEmpty && _attachments.isNotEmpty) {
      _title.text = _attachments.first.name;
    }
    if (_title.text.trim().isEmpty) {
      showToast(context, 'Bitte einen Titel eingeben.', error: true);
      return;
    }
    if ((_kind == EntryKind.document || _kind == EntryKind.file) && _attachments.isEmpty) {
      showToast(
        context,
        _kind == EntryKind.document
            ? 'Bitte mindestens eine Seite scannen.'
            : 'Bitte eine Datei hinzufügen.',
        error: true,
      );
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
    setState(() => _saving = true);
    final List<FileRef> files;
    try {
      final stored = await storeAttachments(context, _attachments);
      // Erkannten Text an die neuen Seiten hängen (wartet auf laufende Erkennung).
      files = [
        for (final (i, ref) in stored.indexed)
          switch (_attachments[i]) {
            final NewAttachment a when _ocr[a] != null => ref.withText(await _ocr[a]),
            _ => ref,
          },
      ];
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Speichern fehlgeschlagen: $e', error: true);
      return;
    }
    final entry = base.copyWith(
      files: files,
      title: _title.text.trim(),
      username: _user.text.trim(),
      password: _pw.text,
      url: _url.text.trim(),
      notes: _notes.text,
      otp: _otp,
      fields: fields,
      updated: now,
    );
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

  Future<void> _scanPages() async {
    final pages = await scanPages(context);
    if (pages == null || !mounted) return;
    setState(() => pages.forEach(_addPage));
  }

  /// Neue Seite anhängen und gleich im Hintergrund den Text erkennen.
  void _addPage(Uint8List jpeg) {
    final a = NewAttachment(
      PickedFile(name: 'Seite ${_attachments.length + 1}.jpg', mime: 'image/jpeg', data: jpeg),
    );
    _attachments.add(a);
    _ocr[a] = MintaScope.of(context).ocr
        .recognize(jpeg)
        .then<String?>((t) => t, onError: (Object _) => null)
        .whenComplete(() {
          if (mounted) setState(() => _ocrDone.add(a));
        });
  }

  int get _ocrPending => _ocr.keys.where((a) => !_ocrDone.contains(a)).length;

  /// Fotos vom Handy wie Scans behandeln (zuschneiden, Filter).
  Future<void> _importPages() async {
    final picked = await pickAttachments(context, imagesOnly: true);
    for (final a in picked) {
      if (!mounted) return a.wipe();
      try {
        final raw = await prepareFromImage(a.file.data);
        a.wipe();
        if (!mounted) return raw.wipe();
        final page = await cropPage(context, raw);
        raw.wipe();
        if (page != null && mounted) setState(() => _addPage(page));
      } on Object catch (e) {
        if (mounted) showToast(context, '${a.name}: $e', error: true);
      }
    }
  }

  Future<void> _addFiles() async {
    final picked = await pickAttachments(context);
    if (picked.isNotEmpty && mounted) setState(() => _attachments.addAll(picked));
  }

  void _removeAt(int i) => setState(() {
    final a = _attachments.removeAt(i);
    if (a is NewAttachment) {
      _ocr.remove(a);
      a.wipe();
    }
  });

  void _moveLeft(int i) {
    if (i == 0) return;
    setState(() => _attachments.insert(i - 1, _attachments.removeAt(i)));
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
                EntryKind.file => 'Titel (leer = Dateiname)',
                _ => 'Titel',
              },
              icon: Icons.title_rounded,
              autofocus:
                  isNew &&
                  widget.initialOtp == null &&
                  _kind != EntryKind.document &&
                  _kind != EntryKind.file,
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
              EntryKind.document => [_pagesSection()],
              EntryKind.file => [_filesSection()],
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

  Widget _pagesSection() {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _attachments.isEmpty
                ? 'Noch keine Seiten'
                : (_attachments.length == 1 ? '1 Seite' : '${_attachments.length} Seiten'),
            style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.72,
            ),
            itemCount: _attachments.length,
            itemBuilder: (context, i) => _PageTile(
              key: ObjectKey(_attachments[i]),
              number: i + 1,
              thumb: AttachmentThumb(item: _attachments[i], cache: _cache),
              onRemove: () => _removeAt(i),
              onMoveLeft: i == 0 ? null : () => _moveLeft(i),
            ),
          ),
          if (_ocrPending > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _ocrPending == 1
                          ? 'Text wird erkannt …'
                          : 'Text wird erkannt ($_ocrPending Seiten) …',
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _scanPages,
            icon: const Icon(Icons.document_scanner_rounded),
            label: Text(_attachments.isEmpty ? 'Scannen' : 'Weitere Seiten scannen'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _importPages,
            icon: const Icon(Icons.photo_library_rounded),
            label: const Text('Foto importieren'),
          ),
        ],
      ),
    );
  }

  Widget _filesSection() {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, a) in _attachments.indexed)
            Container(
              key: ObjectKey(a),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: 44,
                    child: AttachmentThumb(item: a, cache: _cache),
                  ),
                ),
                title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  a is NewAttachment ? '${formatBytes(a.size)} · neu' : formatBytes(a.size),
                ),
                trailing: IconButton(
                  tooltip: 'Entfernen',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => _removeAt(i),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _addFiles,
            icon: const Icon(Icons.add_rounded),
            label: Text(_attachments.isEmpty ? 'Datei auswählen' : 'Weitere Datei'),
          ),
          const SizedBox(height: 6),
          Text(
            'Bis 64 MB pro Datei. Die Datei wird verschlüsselt auf den Stick kopiert; '
            'das Original auf dem Handy bleibt – lösch es dort, wenn es weg soll.',
            style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
          ),
        ],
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

class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.number,
    required this.thumb,
    required this.onRemove,
    this.onMoveLeft,
  });

  final int number;
  final Widget thumb;
  final VoidCallback onRemove;
  final VoidCallback? onMoveLeft;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: c.border)),
            child: thumb,
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: c.inverse, borderRadius: BorderRadius.circular(8)),
              child: Text('$number', style: TextStyle(color: c.onInverse, fontSize: 12)),
            ),
          ),
          Positioned(
            right: 2,
            top: 2,
            child: _MiniButton(
              icon: Icons.close_rounded,
              tooltip: 'Seite entfernen',
              onTap: onRemove,
            ),
          ),
          if (onMoveLeft != null)
            Positioned(
              right: 2,
              bottom: 2,
              child: _MiniButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Nach vorne',
                onTap: onMoveLeft!,
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Material(
      color: c.surface.withValues(alpha: 0.9),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: Padding(padding: const EdgeInsets.all(5), child: Icon(icon, size: 16)),
        ),
      ),
    );
  }
}
