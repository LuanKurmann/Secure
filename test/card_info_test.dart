import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/vault/card_info.dart';

void main() {
  test('Kartenart', () {
    expect(CardBrand.of('4111 1111 1111 1111'), CardBrand.visa);
    expect(CardBrand.of('5500 0000 0000 0004'), CardBrand.mastercard);
    expect(CardBrand.of('2221000000000009'), CardBrand.mastercard);
    expect(CardBrand.of('378282246310005'), CardBrand.amex);
    expect(CardBrand.of('6759649826438453'), CardBrand.maestro);
    expect(CardBrand.of(''), CardBrand.other);
  });

  test('Luhn', () {
    expect(luhnValid('4111 1111 1111 1111'), isTrue);
    expect(luhnValid('4111 1111 1111 1112'), isFalse);
    expect(luhnValid('378282246310005'), isTrue);
    expect(luhnValid('1234'), isFalse);
  });

  test('Formatieren und Maskieren', () {
    expect(formatCardNumber('4111111111111111'), '4111 1111 1111 1111');
    expect(formatCardNumber('378282246310005'), '3782 822463 10005');
    expect(formatCardNumber('41111'), '4111 1');
    expect(maskCardNumber('4111111111111111'), '•••• 1111');
  });

  test('Ablaufdatum', () {
    final now = DateTime(2026, 12, 21);
    expect(expiryState('12/26', now: now), ExpiryState.soon);
    expect(expiryState('11/26', now: now), ExpiryState.expired);
    expect(expiryState('08/2029', now: now), ExpiryState.ok);
    expect(expiryState('31.01.2027', now: now), ExpiryState.soon);
    expect(expiryState('20.12.2026', now: now), ExpiryState.expired);
    expect(expiryState('13/26', now: now), ExpiryState.unknown);
    expect(expiryState('', now: now), ExpiryState.unknown);
  });
}
