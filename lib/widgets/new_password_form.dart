import 'package:material_ui/material_ui.dart';

import '../features/setup/password_strength.dart';
import '../theme/minta_colors.dart';

/// Neues Master-Passwort + Wiederholung + Stärke. Ruft [onSubmit] erst auf,
/// wenn beides passt und das Passwort stark genug ist.
class NewPasswordForm extends StatefulWidget {
  const NewPasswordForm({
    super.key,
    required this.onSubmit,
    required this.submitLabel,
    this.busy = false,
    this.leading = const [],
  });

  final Future<void> Function(String password) onSubmit;
  final String submitLabel;
  final bool busy;

  /// Zusätzliche Felder davor (z. B. aktuelles Passwort).
  final List<Widget> leading;

  @override
  State<NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<NewPasswordForm> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    for (final c in [_pw, _pw2]) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_pw, _pw2]),
      builder: (context, _) {
        final strength = PasswordStrength.of(_pw.text);
        final match = _pw.text.isNotEmpty && _pw.text == _pw2.text;
        final ok = strength.acceptable && match && !widget.busy;
        final color = switch (strength.level) {
          0 => c.border,
          1 => c.dangerText,
          2 => c.warningText,
          _ => c.mintStrong,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...widget.leading,
            _field(_pw, 'Neues Master-Passwort'),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: strength.level / 4,
                minHeight: 6,
                color: color,
                backgroundColor: c.divider,
              ),
            ),
            const SizedBox(height: 6),
            Text(strength.label, style: TextStyle(color: c.textMuted, fontSize: 13)),
            const SizedBox(height: 14),
            _field(
              _pw2,
              'Wiederholen',
              error: _pw2.text.isNotEmpty && !match ? 'Stimmt nicht überein.' : null,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: ok
                  ? () async {
                      final pw = _pw.text;
                      await widget.onSubmit(pw);
                      if (mounted) {
                        _pw.clear();
                        _pw2.clear();
                      }
                    }
                  : null,
              child: widget.busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : Text(widget.submitLabel),
            ),
          ],
        );
      },
    );
  }

  Widget _field(TextEditingController controller, String hint, {String? error}) => TextField(
    controller: controller,
    obscureText: _obscure,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    keyboardType: TextInputType.visiblePassword,
    decoration: InputDecoration(
      hintText: hint,
      errorText: error,
      prefixIcon: const Icon(Icons.key_rounded),
      suffixIcon: IconButton(
        tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
        icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
        onPressed: () => setState(() => _obscure = !_obscure),
      ),
    ),
  );
}
