import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../core/vault/vault_files.dart';
import '../../theme/minta_colors.dart';
import '../setup/password_strength.dart';
import '../scan/scan_jobs.dart';
import 'attachments.dart';
import 'entry_form_screen.dart';
import 'kinds.dart';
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
  final _cache = DecryptedCache();
  int _page = 0;
  bool _ocrBusy = false;
  bool _textExpanded = false;

  @override
  void dispose() {
    _cache.wipe();
    super.dispose();
  }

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
                EntryKind.document => _document(entry),
                EntryKind.file => _fileList(entry),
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
      if (e.apps.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Card(
          children: [
            for (final app in e.apps)
              _Row(
                label: 'Ausfüllen in App',
                value: app,
                mono: true,
                trailing: IconButton(
                  tooltip: 'Verknüpfung entfernen',
                  icon: const Icon(Icons.link_off_rounded),
                  onPressed: () => _unlinkApp(e, app),
                ),
              ),
          ],
        ),
      ],
    ];
  }

  Future<void> _unlinkApp(VaultEntry e, String app) async {
    final contents = MintaScope.of(context).lock.contents;
    try {
      await contents?.upsert(e.copyWith(apps: [...e.apps]..remove(app), updated: DateTime.now()));
      if (mounted) showToast(context, 'Verknüpfung entfernt');
    } on Object catch (err) {
      if (mounted) showToast(context, 'Speichern fehlgeschlagen: $err', error: true);
    }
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

  List<Widget> _document(VaultEntry e) {
    final c = MintaColors.of(context);
    final pages = e.files;
    if (pages.isEmpty) return const [];
    final page = _page.clamp(0, pages.length - 1);
    return [
      AspectRatio(
        aspectRatio: 0.72,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
            ),
            child: PageView.builder(
              itemCount: pages.length,
              onPageChanged: (i) => setState(() {
                _page = i;
                _textExpanded = false;
              }),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => _openViewer(pages, i),
                child: VaultImage(file: pages[i], cache: _cache, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < pages.length && i < 12; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == page ? c.mintStrong : c.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Center(
        child: Text(
          'Seite ${page + 1} von ${pages.length} · antippen zum Vergrößern',
          style: TextStyle(color: c.textMuted, fontSize: 12),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => exportPlain(
          context,
          name: '${_safeName(e.title)}.pdf',
          mime: 'application/pdf',
          bytes: () async {
            final jpgs = [for (final f in pages) await _cache.load(context, f)];
            return pagesToPdf(jpgs);
          },
        ),
        icon: const Icon(Icons.picture_as_pdf_rounded),
        label: const Text('Als PDF exportieren'),
      ),
      const SizedBox(height: 16),
      _pageText(e, page),
      ..._notesCard(e),
    ];
  }

  /// Erkannter Text der aktuellen Seite – oder der Knopf, um ihn zu erkennen.
  Widget _pageText(VaultEntry e, int page) {
    final c = MintaColors.of(context);
    final missing = e.files.where((f) => f.isImage && f.text == null).length;
    final text = e.files[page].text ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.text_snippet_rounded, size: 18, color: c.accentText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Text · Seite ${page + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (text.isNotEmpty) _CopyButton(onPressed: () => _copy('Text', text)),
            ],
          ),
          const SizedBox(height: 6),
          if (_ocrBusy)
            Row(
              children: [
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text('Text wird erkannt …', style: TextStyle(color: c.textMuted)),
              ],
            )
          else if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 220),
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => setState(() => _textExpanded = !_textExpanded),
                  child: Text(
                    text,
                    maxLines: _textExpanded ? null : 8,
                    overflow: _textExpanded ? null : TextOverflow.fade,
                    style: const TextStyle(height: 1.45),
                  ),
                ),
              ),
            )
          else
            Text(
              e.files[page].text == null ? 'Noch nicht erkannt.' : 'Kein Text gefunden.',
              style: TextStyle(color: c.textMuted),
            ),
          if (missing > 0 && !_ocrBusy) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => _recognize(e),
              icon: const Icon(Icons.document_scanner_outlined, size: 18),
              label: Text(missing == 1 ? 'Text erkennen' : 'Text erkennen ($missing Seiten)'),
            ),
          ],
        ],
      ),
    );
  }

  /// Text für ältere Seiten nachträglich erkennen und verschlüsselt speichern.
  Future<void> _recognize(VaultEntry e) async {
    final services = MintaScope.of(context);
    setState(() => _ocrBusy = true);
    try {
      final files = <FileRef>[];
      var unavailable = false;
      for (final f in e.files) {
        if (!f.isImage || f.text != null || unavailable) {
          files.add(f);
          continue;
        }
        final text = await services.ocr.recognize(await _cache.load(context, f));
        if (!mounted) return;
        if (text == null) unavailable = true;
        files.add(f.withText(text));
      }
      final contents = services.lock.contents;
      if (contents == null) return;
      if (!files.any((f) => f.text != null && e.files.any((o) => o.id == f.id && o.text == null))) {
        if (mounted) {
          showToast(context, 'Texterkennung ist auf diesem Gerät nicht verfügbar.', error: true);
        }
        return;
      }
      // Inzwischen geändert? Dann nur die Texte in den aktuellen Stand übernehmen.
      final now = contents.byId(e.id) ?? e;
      final byId = {for (final f in files) f.id: f};
      await contents.upsert(
        now.copyWith(
          files: [for (final f in now.files) f.text == null ? (byId[f.id] ?? f) : f],
          updated: DateTime.now(),
        ),
      );
      if (mounted && unavailable) {
        showToast(context, 'Texterkennung ist auf diesem Gerät nicht verfügbar.', error: true);
      }
    } on Object catch (err) {
      if (mounted) showToast(context, 'Texterkennung fehlgeschlagen: $err', error: true);
    } finally {
      if (mounted) setState(() => _ocrBusy = false);
    }
  }

  List<Widget> _fileList(VaultEntry e) {
    final c = MintaColors.of(context);
    return [
      for (final f in e.files)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ListTile(
            onTap: f.isImage
                ? () => _openViewer(
                    e.files.where((x) => x.isImage).toList(),
                    e.files.where((x) => x.isImage).toList().indexOf(f),
                  )
                : null,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(
                dimension: 48,
                child: AttachmentThumb(item: StoredAttachment(f), cache: _cache),
              ),
            ),
            title: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(formatBytes(f.size)),
            trailing: IconButton(
              tooltip: 'Exportieren',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => exportPlain(
                context,
                name: f.name,
                mime: f.mime,
                bytes: () => _cache.load(context, f),
              ),
            ),
          ),
        ),
      const SizedBox(height: 4),
      Text(
        'Bilder lassen sich hier ansehen. Andere Dateien (z. B. PDF) öffnest du nach dem '
        'Export mit einer passenden App.',
        style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
      ),
      ..._notesCard(e),
    ];
  }

  void _openViewer(List<FileRef> images, int start) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => _ImageViewer(images: images, start: start, cache: _cache),
    ),
  );

  static String _safeName(String s) {
    final t = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return t.isEmpty ? 'Minta-Dokument' : t;
  }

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

/// Vollbild mit Zoomen und Wischen.
class _ImageViewer extends StatefulWidget {
  const _ImageViewer({required this.images, required this.start, required this.cache});

  final List<FileRef> images;
  final int start;
  final DecryptedCache cache;

  @override
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  late int _i = widget.start;
  late final _pages = PageController(initialPage: widget.start);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.images.length}'),
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 6,
          child: Center(
            child: VaultImage(file: widget.images[i], cache: widget.cache, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
