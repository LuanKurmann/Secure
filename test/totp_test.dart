import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/otp/totp.dart';

void main() {
  // RFC 6238, Anhang B.
  final t = [59, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000];
  final sha1 = ['94287082', '07081804', '14050471', '89005924', '69279037', '65353130'];
  final sha256 = ['46119246', '68084774', '67062674', '91819424', '90698825', '77737706'];
  final sha512 = ['90693936', '25091201', '99943326', '93441116', '38618901', '47863826'];
  Uint8List key(int n) => Uint8List.fromList(utf8.encode('1234567890' * 7).sublist(0, n));

  test('RFC-6238-Testvektoren', () {
    for (final (alg, k, want) in [
      (OtpAlgorithm.sha1, key(20), sha1),
      (OtpAlgorithm.sha256, key(32), sha256),
      (OtpAlgorithm.sha512, key(64), sha512),
    ]) {
      final cfg = TotpConfig(secret: k, algorithm: alg, digits: 8);
      for (final (i, s) in t.indexed) {
        expect(
          cfg.codeAt(DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true)),
          want[i],
          reason: '$alg @ $s',
        );
      }
    }
  });

  test('Base32 hin und zurück, tolerant bei Eingabe', () {
    final bytes = Uint8List.fromList(List.generate(20, (i) => i * 13 % 256));
    final enc = base32Encode(bytes);
    expect(base32Decode(enc), bytes);
    final spaced = enc.toLowerCase().replaceAllMapped(RegExp('.{4}'), (m) => '${m[0]} ');
    expect(base32Decode(spaced), bytes);
    expect(() => base32Decode('ABC1'), throwsFormatException);
    expect(() => base32Decode('ABCD'), throwsFormatException, reason: 'zu kurz');
  });

  test('otpauth-URI lesen und schreiben', () {
    final cfg = TotpConfig.parse(
      'otpauth://totp/Beispiel%20Bank:demo%40example.com?secret=JBSWY3DPEHPK3PXP&issuer=Beispiel%20Bank&digits=6',
    );
    expect(cfg.issuer, 'Beispiel Bank');
    expect(cfg.account, 'demo@example.com');
    expect(cfg.digits, 6);
    expect(cfg.period, 30);
    expect(base32Encode(cfg.secret), 'JBSWY3DPEHPK3PXP');

    final again = TotpConfig.parse(cfg.toUri());
    expect(again.issuer, cfg.issuer);
    expect(again.account, cfg.account);
    expect(again.secret, cfg.secret);

    final now = DateTime.utc(2026, 12, 21, 10);
    expect(again.codeAt(now), cfg.codeAt(now));
    expect(cfg.codeAt(now), hasLength(6));
  });

  test('Fehler werden verständlich gemeldet', () {
    expect(
      () => TotpConfig.parse('otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP'),
      throwsFormatException,
    );
    expect(() => TotpConfig.parse('otpauth://totp/x'), throwsFormatException);
    expect(() => TotpConfig.parse('otpauth-migration://offline?data=abc'), throwsFormatException);
    expect(() => TotpConfig.parse('https://example.com'), throwsFormatException);
  });

  test('Restzeit und Formatierung', () {
    final cfg = TotpConfig(secret: key(20));
    expect(cfg.secondsLeft(DateTime.fromMillisecondsSinceEpoch(59 * 1000)), 1);
    expect(cfg.secondsLeft(DateTime.fromMillisecondsSinceEpoch(60 * 1000)), 30);
    expect(formatOtp('123456'), '123 456');
  });
}
