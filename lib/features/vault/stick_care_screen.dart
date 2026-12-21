import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/storage/stick_storage.dart';
import '../../core/vault/vault_contents.dart';
import '../../core/vault/vault_index.dart';
import '../../theme/minta_colors.dart';
import 'kinds.dart';
import 'widgets.dart';

/// Ab hier erinnert Minta an ein Backup.
const backupMaxAge = Duration(days: 30);

/// Unter dieser Grenze warnt Minta, dass der Stick fast voll ist.
const lowSpace = 100 << 20;

/// „heute“, „gestern“, „vor 3 Tagen“, „vor 5 Wochen“ …
String ago(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final days = DateUtils.dateOnly(n).difference(DateUtils.dateOnly(t.toLocal())).inDays;
  if (days <= 0) return 'heute';
  if (days == 1) return 'gestern';
  if (days < 14) return 'vor $days Tagen';
  if (days < 60) return 'vor ${days ~/ 7} Wochen';
  if (days < 730) return 'vor ${days ~/ 30} Monaten';
  return 'vor ${days ~/ 365} Jahren';
}

/// Braucht der Tresor ein Backup? Leere Tresore nicht.
bool backupDue(VaultContents c, [DateTime? now]) {
  if (c.entries.isEmpty) return false;
  final at = c.meta.backupAt;
  return at == null || (now ?? DateTime.now()).difference(at) > backupMaxAge;
}

String backupLabel(VaultMeta meta) {
  final at = meta.backupAt;
  if (at == null) return 'Noch kein Backup';
  return 'Letztes Backup ${ago(at)}';
}

/// Stick-Pflege: Platz, Backup-Stand, Prüfung aller verschlüsselten Dateien.
class StickCareScreen extends StatefulWidget {
  const StickCareScreen({super.key});

  @override
  State<StickCareScreen> createState() => _StickCareScreenState();
}

class _StickCareScreenState extends State<StickCareScreen> {
  StickSpace? _space;
  bool _spaceLoaded = false;
  StickReport? _report;
  (int, int)? _progress;
  bool _cleaning = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_spaceLoaded) _loadSpace();
  }

  Future<void> _loadSpace() async {
    _spaceLoaded = true;
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    if (stick == null) return;
    try {
      final s = await services.repository.storage.space(stick);
      if (mounted) setState(() => _space = s);
    } on Object {
      // Ohne Angabe: Karte zeigt „unbekannt“.
    }
  }

  Future<void> _check() async {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null || _progress != null) return;
    setState(() {
      _progress = (0, 0);
      _error = null;
      _report = null;
    });
    try {
      final r = await contents.check(
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        },
      );
      if (mounted) setState(() => _report = r);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Prüfung abgebrochen: $e');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _cleanUp() async {
    final contents = MintaScope.of(context).lock.contents;
    final report = _report;
    if (contents == null || report == null) return;
    setState(() => _cleaning = true);
    try {
      final n = await contents.cleanUp(report);
      if (!mounted) return;
      showToast(context, n == 1 ? '1 Datei entfernt' : '$n Dateien entfernt');
      await _loadSpace();
      await _check();
    } on Object catch (e) {
      if (mounted) showToast(context, 'Aufräumen fehlgeschlagen: $e', error: true);
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = MintaScope.of(context).lock;
    final contents = lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: const Text('Stick-Pflege')),
      body: ListenableBuilder(
        listenable: contents,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            _spaceCard(contents),
            const SizedBox(height: 12),
            _backupCard(contents),
            const SizedBox(height: 12),
            _checkCard(),
          ],
        ),
      ),
    );
  }

  Widget _spaceCard(VaultContents contents) {
    final c = MintaColors.of(context);
    final s = _space;
    final minta = _report?.mintaBytes;
    final low = s != null && s.free < lowSpace;
    return _Card(
      icon: Icons.sd_storage_rounded,
      title: 'Speicherplatz',
      warn: low,
      children: [
        if (s == null)
          Text(
            _spaceLoaded ? 'Android verrät die Grösse dieses Sticks nicht.' : 'Wird gelesen …',
            style: TextStyle(color: c.textMuted),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: s.total == 0 ? 0 : s.used / s.total,
              minHeight: 10,
              backgroundColor: c.mintTint,
              color: low ? c.dangerText : c.mintStrong,
            ),
          ),
          const SizedBox(height: 8),
          Text('${formatBytes(s.free)} frei von ${formatBytes(s.total)}'),
          if (low)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Der Stick ist fast voll. Neue Scans und Dateien passen bald nicht mehr.',
                style: TextStyle(color: c.dangerText),
              ),
            ),
        ],
        if (minta != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Davon Minta: ${formatBytes(minta)}',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
      ],
    );
  }

  Widget _backupCard(VaultContents contents) {
    final c = MintaColors.of(context);
    final meta = contents.meta;
    final due = backupDue(contents);
    return _Card(
      icon: Icons.sync_rounded,
      title: 'Backup',
      warn: due,
      children: [
        Text(backupLabel(meta), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (meta.backupAt case final at?)
          Text(
            '${_date(at)}${meta.backupStick.isEmpty ? '' : ' · ${meta.backupStick}'}',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        const SizedBox(height: 6),
        Text(
          due
              ? 'Gleiche den Tresor mit deinem zweiten Stick ab. Geht dieser Stick kaputt '
                    'oder verloren, ist sonst alles seit dem letzten Backup weg.'
              : 'Minta erinnert dich, wenn das letzte Backup älter als 30 Tage ist.',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: MintaScope.of(context).lock.startSync,
          icon: const Icon(Icons.sync_rounded),
          label: const Text('Jetzt abgleichen'),
        ),
      ],
    );
  }

  Widget _checkCard() {
    final c = MintaColors.of(context);
    final r = _report;
    final p = _progress;
    return _Card(
      icon: Icons.fact_check_rounded,
      title: 'Stick prüfen',
      warn: r != null && !r.ok,
      children: [
        Text(
          'Liest jede verschlüsselte Datei und prüft, ob sie vollständig und unverändert ist. '
          'Dauert bei vielen Scans etwas.',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 10),
        if (p != null) ...[
          LinearProgressIndicator(value: p.$2 == 0 ? null : p.$1 / p.$2),
          const SizedBox(height: 6),
          Text(
            p.$2 == 0 ? 'Index prüfen …' : '${p.$1} von ${p.$2} Dateien',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        ] else
          OutlinedButton.icon(
            onPressed: _cleaning ? null : _check,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(r == null ? 'Prüfung starten' : 'Erneut prüfen'),
          ),
        if (_error case final e?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(e, style: TextStyle(color: c.dangerText)),
          ),
        if (r != null && p == null) ...[const SizedBox(height: 12), ..._result(r)],
      ],
    );
  }

  List<Widget> _result(StickReport r) {
    final c = MintaColors.of(context);
    Widget line(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
    final problems = [...r.missing, ...r.damaged];
    return [
      if (r.ok)
        line(
          Icons.verified_rounded,
          c.mintStrong,
          r.checked == 0
              ? 'Alles in Ordnung. Index geprüft, keine Dateien vorhanden.'
              : 'Alles in Ordnung. Index und ${r.checked} '
                    '${r.checked == 1 ? 'Datei' : 'Dateien'} geprüft.',
        ),
      if (!r.indexOk)
        line(
          Icons.error_rounded,
          c.dangerText,
          'Der Index auf dem Stick weicht vom offenen Stand ab. Sperre Minta und entsperre neu; '
          'bleibt es so, gleiche mit dem Backup-Stick ab.',
        ),
      for (final x in r.missing)
        line(
          Icons.help_rounded,
          c.dangerText,
          'Fehlt: ${x.file.name} in „${x.entry.title}“ (${x.entry.kind.label})',
        ),
      for (final x in r.damaged)
        line(
          Icons.broken_image_rounded,
          c.dangerText,
          'Beschädigt: ${x.file.name} in „${x.entry.title}“ (${x.entry.kind.label})',
        ),
      if (problems.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Text(
            'Auf dem Backup-Stick sind diese Dateien vermutlich noch heil: Entsperre ihn '
            'und öffne die Einträge dort. Gleiche danach nicht „diesen Stand auf das Backup“ '
            'ab, bevor die Einträge repariert sind.',
            style: TextStyle(color: c.textSecondary, height: 1.4),
          ),
        ),
      if (r.junk > 0) ...[
        line(
          Icons.cleaning_services_rounded,
          c.warningText,
          '${r.junk} ${r.junk == 1 ? 'Rest' : 'Reste'} ohne Eintrag (z. B. nach Abziehen '
          'beim Speichern). Sie sind verschlüsselt und nutzlos.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _cleaning ? null : _cleanUp,
            icon: const Icon(Icons.delete_sweep_rounded),
            label: const Text('Reste entfernen'),
          ),
        ),
      ],
    ];
  }

  static String _date(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year}, ${two(l.hour)}:${two(l.minute)}';
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.children, this.warn = false});

  final IconData icon;
  final String title;
  final List<Widget> children;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: warn ? c.warningText : c.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: warn ? c.warningText : c.accentText),
              const SizedBox(width: 10),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

/// Hinweis auf der Startseite: Backup fällig oder Stick fast voll.
class StickCareHint extends StatefulWidget {
  const StickCareHint({super.key, required this.contents});

  final VaultContents contents;

  @override
  State<StickCareHint> createState() => _StickCareHintState();
}

class _StickCareHintState extends State<StickCareHint> {
  StickSpace? _space;
  int? _spaceVersion;

  void _maybeLoadSpace() {
    // Platz nach jeder Änderung neu lesen (Version des Index).
    if (_spaceVersion == widget.contents.version) return;
    _spaceVersion = widget.contents.version;
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    if (stick == null) return;
    services.repository.storage.space(stick).then((s) {
      if (mounted) setState(() => _space = s);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    _maybeLoadSpace();
    final c = MintaColors.of(context);
    final low = _space != null && _space!.free < lowSpace;
    final due = backupDue(widget.contents);
    final String? text = low
        ? 'Stick fast voll: noch ${formatBytes(_space!.free)} frei'
        : due
        ? '${backupLabel(widget.contents.meta)} – jetzt abgleichen?'
        : null;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      alignment: Alignment.topCenter,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Material(
                color: low ? c.dangerBg : c.warningBg,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => const StickCareScreen()),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(
                      children: [
                        Icon(
                          low ? Icons.sd_storage_rounded : Icons.sync_problem_rounded,
                          color: low ? c.dangerText : c.warningText,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            text,
                            style: TextStyle(
                              color: low ? c.dangerText : c.warningText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: low ? c.dangerText : c.warningText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
