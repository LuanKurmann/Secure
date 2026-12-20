import 'package:flutter_test/flutter_test.dart';
import 'package:minta/features/setup/password_strength.dart';

void main() {
  test('leer, kurz, Folgen und gute Sätze', () {
    expect(PasswordStrength.of('').level, 0);
    expect(PasswordStrength.of('Ab1!').acceptable, isFalse);
    expect(PasswordStrength.of('aaaaaaaaaaaaaaaa').acceptable, isFalse);
    expect(PasswordStrength.of('abcdefghijklmnop').acceptable, isFalse);
    expect(PasswordStrength.of('Mint Tee am Morgen 2026!').level, greaterThanOrEqualTo(3));
  });
}
