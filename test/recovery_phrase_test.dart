import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/vault/bip39_english.dart';
import 'package:minta/core/vault/recovery_phrase.dart';

void main() {
  test('Wortliste hat 2048 eindeutige Wörter', () {
    expect(bip39English.length, 2048);
    expect(bip39English.toSet().length, 2048);
    expect(bip39English.first, 'abandon');
    expect(bip39English.last, 'zoo');
  });

  // Offizieller BIP-39-Testvektor (Trezor): 32 × 0x00.
  test('Testvektor: Nullen ergeben „abandon … art“', () async {
    final p = await RecoveryPhrase.fromEntropy(Uint8List(32));
    expect(p.words.length, 24);
    expect(p.words.take(23).every((w) => w == 'abandon'), isTrue);
    expect(p.words.last, 'art');
  });

  // Testvektor: 32 × 0xff → „zoo … vote“.
  test('Testvektor: 0xff ergibt „zoo … vote“', () async {
    final p = await RecoveryPhrase.fromEntropy(Uint8List(32)..fillRange(0, 32, 0xff));
    expect(p.words.last, 'vote');
    expect(p.words.take(23).every((w) => w == 'zoo'), isTrue);
  });

  test('Eingabe wird geprüft: Hin und zurück', () async {
    final entropy = Uint8List.fromList(List.generate(32, (i) => i * 7));
    final p = await RecoveryPhrase.fromEntropy(entropy);
    final parsed = await RecoveryPhrase.parse('  ${p.words.join('   ').toUpperCase()} ');
    expect(parsed.entropy, entropy);
  });

  test('falsches Wort, falsche Anzahl, falsche Prüfsumme', () async {
    final p = await RecoveryPhrase.fromEntropy(Uint8List(32));
    final words = [...p.words];

    expect(RecoveryPhrase.parse(words.take(23).join(' ')), throwsFormatException);
    expect(RecoveryPhrase.parse([...words.take(23), 'minta'].join(' ')), throwsFormatException);
    // „abandon“ statt „art“ ist ein gültiges Wort, aber die Prüfsumme stimmt nicht.
    expect(RecoveryPhrase.parse([...words.take(23), 'abandon'].join(' ')), throwsFormatException);
  });
}
