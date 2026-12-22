import 'package:material_ui/material_ui.dart';

import '../../core/generator/password_generator.dart';
import '../../theme/minta_colors.dart';
import '../../widgets/minta_ui.dart';
import '../setup/password_strength.dart';

/// Öffnet den Generator; liefert das gewählte Passwort oder `null`.
Future<String?> showGeneratorSheet(BuildContext context) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _GeneratorSheet(),
);

class _GeneratorSheet extends StatefulWidget {
  const _GeneratorSheet();

  @override
  State<_GeneratorSheet> createState() => _GeneratorSheetState();
}

class _GeneratorSheetState extends State<_GeneratorSheet> {
  final _gen = PasswordGenerator();
  var _o = const GeneratorOptions();
  late ({String value, double bits}) _result = _gen.generate(_o);

  void _set(GeneratorOptions o) => setState(() {
    _o = o;
    _result = _gen.generate(o);
  });

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Passwort erzeugen', style: text.headlineSmall?.copyWith(fontSize: 22)),
            const SizedBox(height: 16),
            Segments<GeneratorMode>(
              options: const {
                GeneratorMode.characters: 'Zeichen',
                GeneratorMode.words: 'Wörter',
                GeneratorMode.pin: 'PIN',
              },
              value: _o.mode,
              onChanged: (m) => _set(_o.copyWith(mode: m)),
            ),
            const SizedBox(height: 14),
            Container(
              constraints: const BoxConstraints(minHeight: 76),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  _result.value,
                  key: ValueKey(_result.value),
                  style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 16, height: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ca. ${_result.bits.round()} Bit Zufall',
                    style: TextStyle(color: c.textMuted, fontSize: 12.5),
                  ),
                ),
                if (_o.mode != GeneratorMode.pin)
                  Text(
                    PasswordStrength.of(_result.value).short,
                    style: TextStyle(
                      color: c.accentText,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            ..._options(c),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: cardButton,
                    onPressed: () => _set(_o),
                    child: const Text('Neu würfeln'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: cardButton,
                    onPressed: () => Navigator.pop(context, _result.value),
                    child: const Text('Übernehmen'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _options(MintaColors c) => switch (_o.mode) {
    GeneratorMode.characters => [
      _slider('Länge', _o.length, 8, 64, (v) => _set(_o.copyWith(length: v))),
      Row(
        children: [
          _chip('a-z', _o.lower, (v) => _set(_o.copyWith(lower: v))),
          _chip('A-Z', _o.upper, (v) => _set(_o.copyWith(upper: v))),
          _chip('0-9', _o.digits, (v) => _set(_o.copyWith(digits: v))),
          _chip('#!?', _o.symbols, (v) => _set(_o.copyWith(symbols: v))),
        ],
      ),
    ],
    GeneratorMode.words => [
      _slider('Wörter', _o.wordCount, 3, 10, (v) => _set(_o.copyWith(wordCount: v))),
      Row(
        children: [
          for (final sep in ['-', '.', '_', ' '])
            _chip(
              sep == ' ' ? '␣' : sep,
              _o.separator == sep,
              (_) => _set(_o.copyWith(separator: sep)),
              semantics: sep == ' ' ? 'Leerzeichen' : null,
            ),
        ],
      ),
    ],
    GeneratorMode.pin => [
      _slider('Stellen', _o.pinLength, 4, 12, (v) => _set(_o.copyWith(pinLength: v))),
    ],
  };

  Widget _slider(String label, int value, int min, int max, ValueChanged<int> onChanged) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
            Text(
              '$value',
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w600),
            ),
          ],
        ),
        Slider(
          value: value.toDouble(),
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: max - min,
          semanticFormatterCallback: (v) => '$label ${v.round()}',
          onChanged: (v) => onChanged(v.round()),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, ValueChanged<bool> onSelected, {String? semantics}) {
    final c = MintaColors.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          label: semantics,
          child: TapScale(
            child: GestureDetector(
              onTap: () => onSelected(!selected),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? c.mintTint : c.surface,
                  border: Border.all(color: selected ? c.mintStrong : c.outline, width: 1.5),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  label,
                  style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
