import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/autofill/autofill_port.dart';
import '../../core/autofill/autofill_save.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../vault/widgets.dart';

/// Neu eingetippten Login einer anderen App in Minta speichern.
/// Danach wird sofort gesperrt und der Dialog geschlossen.
class AutofillSaveScreen extends StatefulWidget {
  const AutofillSaveScreen({super.key, required this.request});

  final AutofillRequest request;

  @override
  State<AutofillSaveScreen> createState() => _AutofillSaveScreenState();
}

class _AutofillSaveScreenState extends State<AutofillSaveScreen> {
  final _title = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _loading = true;
  bool _missing = false;
  bool _busy = false;
  bool _obscure = true;
  bool _linkApp = true;

  /// `null` = neuer Eintrag, sonst die ID des zu aktualisierenden Logins.
  String? _target;
  SavePlan? _plan;

  @override
  void initState() {
    super.initState();
    _title.text = suggestedTitle(widget.request);
    _user.text = widget.request.saveUsername;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final services = MintaScope.of(context);
    final data = await services.autofill.saveData();
    if (!mounted) return;
    final contents = services.lock.contents;
    if (data == null || data.password.isEmpty || contents == null) {
      setState(() {
        _loading = false;
        _missing = true;
      });
      return;
    }
    _user.text = data.username;
    _password.text = data.password;
    final plan = planSave(
      contents.entries,
      widget.request,
      username: data.username,
      password: data.password,
    );
    setState(() {
      _loading = false;
      _plan = plan;
      _target = plan.preferred?.id;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    final services = MintaScope.of(context);
    services.lock.lock();
    await services.autofill.cancel();
  }

  Future<void> _save() async {
    final services = MintaScope.of(context);
    final contents = services.lock.contents;
    if (contents == null || _busy || _password.text.isEmpty) return;
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      final target = _target == null ? null : contents.byId(_target!);
      await contents.upsert(
        target == null
            ? newLoginFrom(
                widget.request,
                id: VaultContents.newId(),
                title: _title.text,
                username: _user.text,
                password: _password.text,
                linkApp: _linkApp,
                now: now,
              )
            : updatedLogin(
                target,
                widget.request,
                username: _user.text,
                password: _password.text,
                linkApp: _linkApp,
                now: now,
              ),
      );
      if (!mounted) return;
      await _close();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, 'Speichern fehlgeschlagen: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final r = widget.request;
    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_missing) {
      body = _message(
        c,
        icon: Icons.hourglass_empty_rounded,
        title: 'Nichts mehr zu speichern',
        text: 'Der Login wurde schon abgeholt oder ist abgelaufen. Tippe ihn nochmals in der App ein.',
      );
    } else if (_plan?.alreadySaved case final same?) {
      body = _message(
        c,
        icon: Icons.check_circle_rounded,
        title: 'Schon gespeichert',
        text:
            'Dieser Login steht bereits unter „${same.title.isEmpty ? 'Ohne Titel' : same.title}“ in Minta.',
      );
    } else {
      body = _form(c, r);
    }
    return Scaffold(
      body: SafeArea(
        top: false,
        child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: body),
      ),
    );
  }

  Widget _message(
    MintaColors c, {
    required IconData icon,
    required String title,
    required String text,
  }) {
    return ListView(
      key: ValueKey(title),
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
      children: [
        EmptyState(icon: icon, title: title, body: text),
        const SizedBox(height: 24),
        FilledButton(onPressed: _close, child: const Text('Schliessen')),
      ],
    );
  }

  Widget _form(MintaColors c, AutofillRequest r) {
    final plan = _plan!;
    final isNew = _target == null;
    return ListView(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      children: [
        Text(
          'Login speichern',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: c.text),
        ),
        const SizedBox(height: 4),
        Text(
          r.isBrowser
              ? 'Für ${r.webDomain.isEmpty ? r.displayName : r.webDomain}'
              : 'Für die App ${r.displayName}',
          style: TextStyle(color: c.textSecondary),
        ),
        const SizedBox(height: 16),
        if (plan.candidates.isNotEmpty) ...[
          Text(
            'Bestehender Login gefunden',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: c.textSecondary),
          ),
          const SizedBox(height: 4),
          RadioGroup<String?>(
            groupValue: _target,
            onChanged: (v) => setState(() => _target = v),
            child: Column(
              children: [
                for (final e in plan.candidates)
                  RadioListTile<String?>(
                    key: ValueKey('save-${e.id}'),
                    contentPadding: EdgeInsets.zero,
                    value: e.id,
                    title: Text('„${e.title.isEmpty ? 'Ohne Titel' : e.title}“ aktualisieren'),
                    subtitle: Text(
                      [e.username, e.displayHost].where((s) => s.isNotEmpty).join(' · '),
                    ),
                  ),
                const RadioListTile<String?>(
                  key: ValueKey('save-new'),
                  contentPadding: EdgeInsets.zero,
                  value: null,
                  title: Text('Als neuen Login speichern'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (isNew) _field(_title, 'Titel', icon: Icons.title_rounded),
        _field(_user, 'Benutzername / E-Mail', icon: Icons.person_rounded),
        _field(_password, 'Passwort', icon: Icons.key_rounded, secret: true),
        if (!r.isBrowser)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _linkApp,
            onChanged: (v) => setState(() => _linkApp = v),
            title: const Text('Mit dieser App verknüpfen'),
            subtitle: Text(
              '${r.packageName} – nur nötig, wenn es die echte App ist.',
              style: TextStyle(color: c.textSecondary, fontSize: 12.5),
            ),
          ),
        if (!isNew)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Das bisherige Passwort wird ersetzt. Speichere nur, wenn die Anmeldung geklappt hat.',
              style: TextStyle(color: c.warningText, fontSize: 13, height: 1.4),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_rounded),
          label: Text(isNew ? 'Verschlüsselt speichern' : 'Passwort aktualisieren'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: _busy ? null : _close, child: const Text('Nicht speichern')),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required IconData icon,
    bool secret = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: secret && _obscure,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        style: secret ? const TextStyle(fontFamily: 'JetBrainsMono') : null,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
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
}
