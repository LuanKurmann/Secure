import 'package:material_ui/material_ui.dart';

import '../../core/generator/password_generator.dart';
import '../../theme/minta_colors.dart';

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
            Text('Passwort erzeugen', style: text.headlineSmall),
            const SizedBox(height: 16),
            SegmentedButton<GeneratorMode>(
              segments: const [
                ButtonSegment(value: GeneratorMode.characters, label: Text('Zeichen')),
                ButtonSegment(value: GeneratorMode.words, label: Text('Wörter')),
                ButtonSegment(value: GeneratorMode.pin, label: Text('PIN')),
              ],
              selected: {_o.mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _set(_o.copyWith(mode: s.first)),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        _result.value,
                        key: ValueKey(_result.value),
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Neu erzeugen',
                    onPressed: () => _set(_o),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '≈ ${_result.bits.round()} Bit Zufall',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            ..._options(c),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context, _result.value),
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _options(MintaColors c) => switch (_o.mode) {
    GeneratorMode.characters => [
      _slider('Länge', _o.length, 8, 64, (v) => _set(_o.copyWith(length: v))),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _chip('abc', _o.lower, (v) => _set(_o.copyWith(lower: v))),
          _chip('ABC', _o.upper, (v) => _set(_o.copyWith(upper: v))),
          _chip('123', _o.digits, (v) => _set(_o.copyWith(digits: v))),
          _chip('#!?', _o.symbols, (v) => _set(_o.copyWith(symbols: v))),
        ],
      ),
    ],
    GeneratorMode.words => [
      _slider('Wörter', _o.wordCount, 3, 10, (v) => _set(_o.copyWith(wordCount: v))),
      Wrap(
        spacing: 8,
        children: [
          for (final sep in ['-', '.', '_', ' '])
            ChoiceChip(
              label: Text(sep == ' ' ? 'Leerzeichen' : sep),
              selected: _o.separator == sep,
              onSelected: (_) => _set(_o.copyWith(separator: sep)),
            ),
        ],
      ),
    ],
    GeneratorMode.pin => [
      _slider('Stellen', _o.pinLength, 4, 12, (v) => _set(_o.copyWith(pinLength: v))),
    ],
  };

  Widget _slider(String label, int value, int min, int max, ValueChanged<int> onChanged) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.end,
            style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, ValueChanged<bool> onSelected) => FilterChip(
    label: Text(label, style: const TextStyle(fontFamily: 'JetBrainsMono')),
    selected: selected,
    onSelected: onSelected,
  );
}
