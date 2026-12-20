import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/generator/password_generator.dart';

void main() {
  final gen = PasswordGenerator();

  test('Zeichen: Länge und alle gewählten Gruppen enthalten', () {
    for (var i = 0; i < 200; i++) {
      final r = gen.generate(const GeneratorOptions(length: 12));
      expect(r.value.length, 12);
      expect(r.value, matches(RegExp('[a-z]')));
      expect(r.value, matches(RegExp('[A-Z]')));
      expect(r.value, matches(RegExp('[0-9]')));
      expect(r.value, matches(RegExp(r'[^a-zA-Z0-9]')));
      expect(r.value, isNot(matches(RegExp('[lIO0]'))));
    }
  });

  test('nur Ziffern abgewählt → keine Ziffern', () {
    final r = gen.generate(const GeneratorOptions(length: 40, digits: false));
    expect(r.value, isNot(matches(RegExp('[0-9]'))));
  });

  test('Wörter und PIN', () {
    final w = gen.generate(
      const GeneratorOptions(mode: GeneratorMode.words, wordCount: 5, separator: '.'),
    );
    expect(w.value.split('.').length, 5);
    expect(w.bits, 55);

    final p = gen.generate(const GeneratorOptions(mode: GeneratorMode.pin, pinLength: 8));
    expect(p.value, matches(RegExp(r'^\d{8}$')));
  });

  test('keine Wiederholungen bei 1000 Passwörtern', () {
    final seen = {for (var i = 0; i < 1000; i++) gen.generate(const GeneratorOptions()).value};
    expect(seen.length, 1000);
  });
}
