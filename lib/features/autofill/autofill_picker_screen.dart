import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/autofill/autofill_match.dart';
import '../../core/autofill/autofill_port.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../vault/widgets.dart';

/// Leiste oben im Autofill-Dialog: Für wen wird ausgefüllt? Mit Abbrechen.
class AutofillFrame extends StatelessWidget {
  const AutofillFrame({super.key, required this.request, required this.child});

  final AutofillRequest request;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final domain = request.webDomain;
    return Material(
      color: c.background,
      child: Column(
        children: [
          Container(
            color: c.mintTint,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    Icon(
                      request.isSave ? Icons.save_alt_rounded : Icons.password_rounded,
                      size: 20,
                      color: c.accentText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${request.isSave ? 'Speichern' : 'Ausfüllen'} für ${request.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600, color: c.accentText),
                          ),
                          if (domain.isNotEmpty)
                            Text(
                              request.isBrowser ? domain : '$domain (Angabe der App)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => MintaScope.of(context).autofill.cancel(),
                      child: const Text('Abbrechen'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            // Eigener Semantik-Container: Seiten des Navigators blenden sonst alles
            // aus, was vor ihnen gezeichnet wurde – auch diese Leiste (TalkBack).
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
            ),
          ),
        ],
      ),
    );
  }
}

/// Login für eine andere App auswählen. Nach dem Ausfüllen wird sofort gesperrt.
class AutofillPickerScreen extends StatefulWidget {
  const AutofillPickerScreen({super.key, required this.request});

  final AutofillRequest request;

  @override
  State<AutofillPickerScreen> createState() => _AutofillPickerScreenState();
}

class _AutofillPickerScreenState extends State<AutofillPickerScreen> {
  final _search = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pick(VaultEntry entry, MatchLevel level) async {
    if (_busy) return;
    final services = MintaScope.of(context);
    final r = widget.request;
    var remember = false;
    if (level != MatchLevel.sure) {
      final answer = await showDialog<bool>(
        context: context,
        builder: (_) => _ConfirmDialog(entry: entry, request: r),
      );
      if (answer == null || !mounted) return;
      remember = answer;
    }
    setState(() => _busy = true);
    try {
      final contents = services.lock.contents;
      if (remember && contents != null && !entry.apps.contains(r.packageName)) {
        await contents.upsert(
          entry.copyWith(apps: [...entry.apps, r.packageName], updated: DateTime.now()),
        );
      }
      final ok = await services.autofill.fill(username: entry.username, password: entry.password);
      if (!mounted) return;
      if (ok) {
        services.lock.lock();
      } else {
        setState(() => _busy = false);
        showToast(context, 'Dieser Eintrag hat nichts zum Ausfüllen.', error: true);
      }
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, 'Ausfüllen fehlgeschlagen: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return Scaffold(
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([contents, _search]),
          builder: (context, _) {
            final q = _search.text;
            final all = matchEntries(contents.entries.where((e) => e.matches(q)), widget.request);
            final empty = all.sure.isEmpty && all.maybe.isEmpty && all.others.isEmpty;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                SearchField(controller: _search, hint: 'Login suchen'),
                const SizedBox(height: 8),
                if (empty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: EmptyState(
                      icon: Icons.password_rounded,
                      title: q.isEmpty ? 'Noch keine Logins' : 'Nichts gefunden',
                      body: q.isEmpty
                          ? 'Lege Logins in Minta an, dann kannst du sie hier ausfüllen.'
                          : 'Versuche einen anderen Suchbegriff.',
                    ),
                  ),
                ..._section('Passend', all.sure, MatchLevel.sure, c),
                ..._section('Vielleicht passend', all.maybe, MatchLevel.maybe, c),
                ..._section(
                  all.sure.isEmpty && all.maybe.isEmpty ? 'Alle Logins' : 'Weitere Logins',
                  all.others,
                  MatchLevel.none,
                  c,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _section(String title, List<VaultEntry> entries, MatchLevel level, MintaColors c) {
    if (entries.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
        child: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: c.textSecondary),
        ),
      ),
      for (final e in entries)
        EntryTile(key: ValueKey('af-${e.id}'), entry: e, onTap: () => _pick(e, level)),
    ];
  }
}

/// Rückfrage bei nicht bestätigter Zuordnung. Ergebnis: `true` = für diese
/// App merken, `false` = nur dieses Mal, `null` = abbrechen.
class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({required this.entry, required this.request});

  final VaultEntry entry;
  final AutofillRequest request;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  bool _remember = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final e = widget.entry;
    final title = e.title.isEmpty ? 'Ohne Titel' : e.title;
    final host = e.displayHost;
    final String body;
    if (r.isBrowser) {
      body = r.webDomain.isEmpty
          ? '„$title“ in ${r.displayName} ausfüllen? Die Seite ist unbekannt.'
          : '„$title“${host.isEmpty ? '' : ' ($host)'} auf ${r.webDomain} ausfüllen? '
                'Die Adresse passt nicht – prüfe, dass es die richtige Seite ist.';
    } else {
      body =
          '„$title“ in der App ${r.displayName} ausfüllen? '
          'Prüfe, dass es die echte App ist.';
    }
    return AlertDialog(
      title: const Text('Wirklich ausfüllen?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(body),
          if (!r.isBrowser) ...[
            const SizedBox(height: 8),
            Text(
              r.packageName,
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12.5),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _remember,
              onChanged: (v) => setState(() => _remember = v),
              title: const Text('Für diese App merken'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(
          onPressed: () => Navigator.pop(context, !r.isBrowser && _remember),
          child: const Text('Ausfüllen'),
        ),
      ],
    );
  }
}
