import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/card_info.dart';
import '../../core/vault/entry.dart';
import '../../core/vault/vault_files.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../theme/minta_theme.dart';
import '../../widgets/minta_ui.dart';
import '../setup/password_strength.dart';
import '../scan/scan_jobs.dart';
import 'attachments.dart';
import 'card_views.dart';
import 'entry_form_screen.dart';
import 'generator_sheet.dart';
import 'kinds.dart';
import 'stick_care_screen.dart';
import 'totp_view.dart';
import 'vault_nav.dart';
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
      context: VaultNav.fullContext(context),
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
        final visual = entry.kind == EntryKind.card || entry.kind == EntryKind.identity;
        return VaultPage(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Enter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!visual) ...[_head(entry), const SizedBox(height: 18)],
                  ...switch (entry.kind) {
                    EntryKind.password => _password(entry),
                    EntryKind.note => _note(entry),
                    EntryKind.totp => _totp(entry),
                    EntryKind.card => _card(entry),
                    EntryKind.identity => _identity(entry),
                    EntryKind.document => _document(entry),
                    EntryKind.file => _fileList(entry),
                  },
                  const SizedBox(height: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    onPressed: () => _edit(entry),
                    child: const Text('Bearbeiten'),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton(
                      onPressed: () => _delete(entry),
                      style: TextButton.styleFrom(
                        foregroundColor: MintaColors.of(context).dangerText,
                      ),
                      child: const Text('Löschen'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Geändert ${_date(entry.updated)} · erstellt ${_date(entry.created)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _head(VaultEntry entry) {
    final c = MintaColors.of(context);
    final title = Text(
      entry.title.isEmpty ? 'Ohne Titel' : entry.title,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 26, height: 1.15),
    );
    if (entry.kind == EntryKind.note) return title;
    return Row(
      children: [
        Hero(
          tag: 'avatar-${entry.id}',
          child: EntryAvatar(entry: entry, size: 60),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              const SizedBox(height: 3),
              Text(
                'geändert ${ago(entry.updated)}',
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _edit(VaultEntry entry, {String? newPassword}) => Navigator.push<void>(
    VaultNav.fullContext(context),
    MaterialPageRoute(
      builder: (_) =>
          EntryFormScreen(kind: entry.kind, existing: entry, initialPassword: newPassword),
    ),
  );

  /// Neues Passwort erzeugen. Gespeichert wird erst im Formular, damit das
  /// alte nicht verloren geht, bevor es auf der Webseite geändert ist.
  Future<void> _regenerate(VaultEntry entry) async {
    final value = await showGeneratorSheet(VaultNav.fullContext(context));
    if (value != null && mounted) _edit(entry, newPassword: value);
  }

  List<Widget> _password(VaultEntry e) {
    final c = MintaColors.of(context);
    final strength = PasswordStrength.of(e.password);
    final rows = [
      if (e.username.isNotEmpty)
        _Row(
          label: 'Benutzername',
          value: e.username,
          actions: [_CopyButton(onPressed: () => _copy('Benutzername', e.username))],
        ),
      if (e.password.isNotEmpty) _secretRow('Passwort', e.password, dots: 14),
      if (e.url.isNotEmpty) _Row(label: 'Webseite', value: e.url),
      for (final app in e.apps)
        _Row(
          label: 'Autofill für',
          value: app,
          mono: true,
          icon: MintaIcons.check,
          actions: [
            SquareButton(
              tooltip: 'Verknüpfung entfernen',
              icon: MintaIcons.unlink,
              onPressed: () => _unlinkApp(e, app),
            ),
          ],
        ),
      if (e.password.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Stärke', style: TextStyle(color: c.textMuted, fontSize: 12)),
              const SizedBox(height: 7),
              Row(
                children: [
                  StrengthBars(level: strength.level, barWidth: 38),
                  const SizedBox(width: 10),
                  Text(
                    strength.short,
                    style: TextStyle(
                      color: switch (strength.level) {
                        1 => c.dangerText,
                        2 => c.warningText,
                        _ => c.accentText,
                      },
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
    ];
    return [
      if (rows.isNotEmpty) GroupCard(children: rows),
      if (isWeak(e)) ...[
        const SizedBox(height: 12),
        const NoticeBar(text: 'Dieses Passwort ist leicht zu erraten. Ersetze es am besten jetzt.'),
      ],
      if (e.otp.isNotEmpty) ...[const SizedBox(height: 12), TotpCard(uri: e.otp)],
      ..._notesCard(e),
      const SizedBox(height: 18),
      FilledButton.icon(
        style: mintButton(context),
        onPressed: () => _regenerate(e),
        icon: const Icon(MintaIcons.refresh, size: 18),
        label: const Text('Neues Passwort generieren'),
      ),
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
    MintaCard(
      padding: const EdgeInsets.all(18),
      child: Text(
        e.notes,
        style: const TextStyle(fontFamily: MintaFonts.mono, fontSize: 14, height: 1.65),
      ),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      style: mintButton(context),
      onPressed: () => _copy('Notiz', e.notes),
      icon: const Icon(MintaIcons.copy, size: 18),
      label: const Text('Kopieren'),
    ),
  ];

  List<Widget> _totp(VaultEntry e) => [
    TotpCard(uri: e.otp),
    if (e.username.isNotEmpty) ...[
      const SizedBox(height: 12),
      GroupCard(
        children: [
          _Row(
            label: 'Konto',
            value: e.username,
            actions: [_CopyButton(onPressed: () => _copy('Konto', e.username))],
          ),
        ],
      ),
    ],
    ..._notesCard(e),
  ];

  List<Widget> _card(VaultEntry e) => [
    ..._visual(e),
    ..._rows([
      if (e.field(F.holder).isNotEmpty) _plainRow('Inhaber', e.field(F.holder)),
      if (e.field(F.expiry).isNotEmpty) _plainRow('Gültig bis', e.field(F.expiry)),
      if (e.field(F.cvc).isNotEmpty) _secretRow('Prüfnummer', e.field(F.cvc), dots: 3),
      if (e.field(F.pin).isNotEmpty) _secretRow('PIN', e.field(F.pin), dots: 4),
    ]),
    ..._notesCard(e),
    ..._cardActions(e, digitsOnly(e.field(F.number))),
  ];

  List<Widget> _identity(VaultEntry e) => [
    ..._visual(e),
    ..._rows([
      if (e.field(F.docType).isNotEmpty) _Row(label: 'Art', value: e.field(F.docType)),
      if (e.field(F.name).isNotEmpty) _plainRow('Name', e.field(F.name)),
      if (e.field(F.birth).isNotEmpty) _Row(label: 'Geburtsdatum', value: e.field(F.birth)),
      if (e.field(F.issued).isNotEmpty) _Row(label: 'Ausgestellt', value: e.field(F.issued)),
      if (e.field(F.expiry).isNotEmpty) _Row(label: 'Gültig bis', value: e.field(F.expiry)),
      if (e.field(F.authority).isNotEmpty) _Row(label: 'Behörde', value: e.field(F.authority)),
    ]),
    ..._notesCard(e),
    ..._cardActions(e, e.field(F.number)),
  ];

  List<Widget> _visual(VaultEntry e) => [
    GestureDetector(
      onTap: () => setState(() => _revealed = !_revealed),
      child: PaymentCardView(entry: e, revealed: _revealed, height: 210),
    ),
    const SizedBox(height: 16),
    ..._expiryHint(e.field(F.expiry)),
  ];

  List<Widget> _rows(List<Widget> rows) => [if (rows.isNotEmpty) GroupCard(children: rows)];

  List<Widget> _cardActions(VaultEntry e, String number) => [
    const SizedBox(height: 16),
    Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () => setState(() => _revealed = !_revealed),
            child: Text(_revealed ? 'Verbergen' : 'Anzeigen'),
          ),
        ),
        if (number.isNotEmpty) ...[
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: mintButton(context, height: 50).copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
              ),
              onPressed: () => _copy('Nummer', number),
              child: const Text('Nummer kopieren', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ],
    ),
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
        style: mintButton(context),
        onPressed: () => exportPlain(
          context,
          name: '${_safeName(e.title)}.pdf',
          mime: 'application/pdf',
          bytes: () async {
            final jpgs = [for (final f in pages) await _cache.load(context, f)];
            return pagesToPdf(jpgs);
          },
        ),
        icon: const Icon(MintaIcons.document),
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
              Icon(MintaIcons.text, size: 18, color: c.accentText),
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
              icon: const Icon(MintaIcons.scan, size: 18),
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
              icon: const Icon(MintaIcons.share),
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
    VaultNav.fullContext(context),
    MaterialPageRoute(
      builder: (_) => _ImageViewer(images: images, start: start, cache: _cache),
    ),
  );

  static String _safeName(String s) {
    final t = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return t.isEmpty ? 'Minta-Dokument' : t;
  }

  List<Widget> _expiryHint(String expiry) {
    final state = expiryState(expiry);
    if (state != ExpiryState.soon && state != ExpiryState.expired) return const [];
    final expired = state == ExpiryState.expired;
    return [
      NoticeBar(
        text: expired ? 'Abgelaufen' : 'Läuft bald ab ($expiry)',
        icon: expired ? MintaIcons.expired : MintaIcons.otp,
        danger: expired,
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _plainRow(String label, String value) => _Row(
    label: label,
    value: value,
    actions: [_CopyButton(onPressed: () => _copy(label, value))],
  );

  Widget _secretRow(String label, String value, {int dots = 8}) => _Row(
    label: label,
    value: _revealed ? value : '•' * dots,
    mono: true,
    actions: [
      SquareButton(
        tooltip: _revealed ? 'Verbergen' : 'Anzeigen',
        icon: _revealed ? MintaIcons.eyeOff : MintaIcons.eye,
        onPressed: () => setState(() => _revealed = !_revealed),
      ),
      _CopyButton(onPressed: () => _copy(label, value)),
    ],
  );

  List<Widget> _notesCard(VaultEntry e) => [
    if (e.notes.isNotEmpty) ...[
      const SizedBox(height: 12),
      GroupCard(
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

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.actions = const [],
    this.mono = false,
    this.icon,
  });

  final String label;
  final String value;
  final List<Widget> actions;
  final bool mono;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 15, color: c.accentText),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, ?current],
                        ),
                        child: Text(
                          value,
                          key: ValueKey(value),
                          style: TextStyle(
                            fontSize: mono ? 14 : 15,
                            fontFamily: mono ? MintaFonts.mono : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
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
      SquareButton(tooltip: 'Kopieren', icon: MintaIcons.copy, onPressed: onPressed);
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
