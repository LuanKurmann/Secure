import 'dart:math';

import '../vault/bip39_english.dart';

enum GeneratorMode { characters, words, pin }

/// Einstellungen des Generators (im UI veränderbar).
final class GeneratorOptions {
  const GeneratorOptions({
    this.mode = GeneratorMode.characters,
    this.length = 20,
    this.lower = true,
    this.upper = true,
    this.digits = true,
    this.symbols = true,
    this.wordCount = 5,
    this.separator = '-',
    this.pinLength = 6,
  });

  final GeneratorMode mode;
  final int length;
  final bool lower;
  final bool upper;
  final bool digits;
  final bool symbols;
  final int wordCount;
  final String separator;
  final int pinLength;

  GeneratorOptions copyWith({
    GeneratorMode? mode,
    int? length,
    bool? lower,
    bool? upper,
    bool? digits,
    bool? symbols,
    int? wordCount,
    String? separator,
    int? pinLength,
  }) => GeneratorOptions(
    mode: mode ?? this.mode,
    length: length ?? this.length,
    lower: lower ?? this.lower,
    upper: upper ?? this.upper,
    digits: digits ?? this.digits,
    symbols: symbols ?? this.symbols,
    wordCount: wordCount ?? this.wordCount,
    separator: separator ?? this.separator,
    pinLength: pinLength ?? this.pinLength,
  );
}

/// Zufallspasswörter aus dem System-CSPRNG, ohne Modulo-Verzerrung
/// (`Random.nextInt` ist gleichverteilt).
final class PasswordGenerator {
  PasswordGenerator([Random? random]) : _r = random ?? Random.secure();

  final Random _r;

  // Ohne leicht verwechselbare Zeichen (l, I, O, 0).
  static const _lower = 'abcdefghijkmnopqrstuvwxyz';
  static const _upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _digits = '123456789';
  static const _symbols = r'!#$%&*+-=?@_~';

  ({String value, double bits}) generate(GeneratorOptions o) => switch (o.mode) {
    GeneratorMode.characters => _chars(o),
    GeneratorMode.words => _words(o),
    GeneratorMode.pin => _pin(o),
  };

  ({String value, double bits}) _chars(GeneratorOptions o) {
    final sets = [
      if (o.lower) _lower,
      if (o.upper) _upper,
      if (o.digits) _digits,
      if (o.symbols) _symbols,
    ];
    if (sets.isEmpty) sets.add(_lower);
    final pool = sets.join();
    // Aus jeder gewählten Gruppe mindestens ein Zeichen – neu ziehen statt
    // nachträglich einsetzen, damit die Verteilung gleichmäßig bleibt.
    while (true) {
      final chars = List.generate(o.length, (_) => pool[_r.nextInt(pool.length)]);
      final value = chars.join();
      if (o.length < sets.length || sets.every((s) => chars.any(s.contains))) {
        return (value: value, bits: o.length * log(pool.length) / ln2);
      }
    }
  }

  ({String value, double bits}) _words(GeneratorOptions o) {
    final words = List.generate(o.wordCount, (_) => bip39English[_r.nextInt(bip39English.length)]);
    return (value: words.join(o.separator), bits: o.wordCount * 11.0);
  }

  ({String value, double bits}) _pin(GeneratorOptions o) {
    final digits = List.generate(o.pinLength, (_) => _r.nextInt(10)).join();
    return (value: digits, bits: o.pinLength * log(10) / ln2);
  }
}
