import 'dart:math';

/// Grobe, ehrliche Schätzung der Passwort-Stärke (ohne Wörterbuch).
///
/// Bewusst streng: Wiederholungen und Folgen werden abgewertet. Ein echtes
/// Wörterbuch-Modell (wie zxcvbn) kommt später.
final class PasswordStrength {
  const PasswordStrength._(this.bits, this.length);

  static const minLength = 12;

  /// Geschätzte Entropie in Bit.
  final double bits;
  final int length;

  /// 0 = leer, 1 = schwach, 2 = okay, 3 = stark, 4 = sehr stark.
  int get level {
    if (length == 0) return 0;
    if (length < minLength || bits < 50) return 1;
    if (bits < 65) return 2;
    if (bits < 90) return 3;
    return 4;
  }

  bool get acceptable => level >= 2;

  String get label => switch (level) {
    0 => 'Noch leer',
    1 when length < minLength => 'Zu kurz – mindestens $minLength Zeichen',
    1 => 'Schwach',
    2 => 'Okay – länger wäre besser',
    3 => 'Stark',
    _ => 'Sehr stark',
  };

  /// Ein bis zwei Worte, für Balken und Listen.
  String get short => switch (level) {
    0 => 'Leer',
    1 => 'Schwach',
    2 => 'Okay',
    3 => 'Stark',
    _ => 'Sehr stark',
  };

  factory PasswordStrength.of(String pw) {
    if (pw.isEmpty) return const PasswordStrength._(0, 0);
    var pool = 0;
    if (pw.contains(RegExp('[a-zäöüß]'))) pool += 30;
    if (pw.contains(RegExp('[A-ZÄÖÜ]'))) pool += 29;
    if (pw.contains(RegExp('[0-9]'))) pool += 10;
    if (pw.contains(RegExp(r'[^a-zA-Z0-9äöüßÄÖÜ]'))) pool += 33;

    // Effektive Länge: direkte Wiederholungen und Folgen (abc, 123) zählen halb.
    var effective = 1.0;
    final units = pw.runes.toList();
    for (var i = 1; i < units.length; i++) {
      final d = units[i] - units[i - 1];
      effective += (d == 0 || d.abs() == 1) ? 0.5 : 1;
    }
    final bits = effective * log(max(pool, 10)) / ln2;
    return PasswordStrength._(bits, units.length);
  }
}
