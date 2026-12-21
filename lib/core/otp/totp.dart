import 'dart:typed_data';

import 'package:cryptography/dart.dart';

/// Hash für TOTP. SHA-1 ist bei 2FA Standard (RFC 6238) und dort
/// unbedenklich: HMAC-SHA-1 ist weiterhin nicht gebrochen.
enum OtpAlgorithm { sha1, sha256, sha512 }

/// Zeitbasierte Einmal-Codes (TOTP, RFC 6238).
///
/// Wird im Eintrag als `otpauth://`-URI gespeichert – dasselbe Format, das
/// der QR-Code der Webseite enthält. Damit bleibt der Export kompatibel.
final class TotpConfig {
  const TotpConfig({
    required this.secret,
    this.issuer = '',
    this.account = '',
    this.algorithm = OtpAlgorithm.sha1,
    this.digits = 6,
    this.period = 30,
  });

  final Uint8List secret;
  final String issuer;
  final String account;
  final OtpAlgorithm algorithm;
  final int digits;
  final int period;

  /// Liest `otpauth://totp/...` oder einen nackten Base32-Schlüssel.
  /// Wirft [FormatException] mit deutscher Meldung.
  static TotpConfig parse(String input) {
    final raw = input.trim();
    if (raw.isEmpty) throw const FormatException('Kein Schlüssel eingegeben.');
    if (!raw.toLowerCase().startsWith('otpauth')) {
      return TotpConfig(secret: base32Decode(raw));
    }
    if (raw.toLowerCase().startsWith('otpauth-migration')) {
      throw const FormatException(
        'Das ist ein Export aus Google Authenticator. Bitte die Konten einzeln übertragen.',
      );
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme.toLowerCase() != 'otpauth') {
      throw const FormatException('Unbekanntes QR-Format.');
    }
    if (uri.host.toLowerCase() == 'hotp') {
      throw const FormatException('Zählerbasierte Codes (HOTP) werden noch nicht unterstützt.');
    }
    if (uri.host.toLowerCase() != 'totp') throw const FormatException('Unbekanntes QR-Format.');

    final q = uri.queryParameters;
    final secretText = q['secret'];
    if (secretText == null || secretText.isEmpty) {
      throw const FormatException('Im QR-Code fehlt der Schlüssel.');
    }

    // Label: "Issuer:konto" oder nur "konto".
    var label = Uri.decodeComponent(uri.path.replaceFirst('/', ''));
    var issuer = q['issuer'] ?? '';
    final colon = label.indexOf(':');
    if (colon >= 0) {
      if (issuer.isEmpty) issuer = label.substring(0, colon).trim();
      label = label.substring(colon + 1).trim();
    }

    final algorithm = switch ((q['algorithm'] ?? 'SHA1').toUpperCase()) {
      'SHA1' => OtpAlgorithm.sha1,
      'SHA256' => OtpAlgorithm.sha256,
      'SHA512' => OtpAlgorithm.sha512,
      _ => throw const FormatException('Unbekanntes Hash-Verfahren im QR-Code.'),
    };
    final digits = int.tryParse(q['digits'] ?? '6');
    final period = int.tryParse(q['period'] ?? '30');
    if (digits == null || digits < 6 || digits > 8) {
      throw const FormatException('Ungültige Stellenzahl im QR-Code.');
    }
    if (period == null || period < 10 || period > 300) {
      throw const FormatException('Ungültiges Zeitintervall im QR-Code.');
    }
    return TotpConfig(
      secret: base32Decode(secretText),
      issuer: issuer,
      account: label,
      algorithm: algorithm,
      digits: digits,
      period: period,
    );
  }

  /// Zurück als `otpauth://`-URI (so wird es gespeichert).
  String toUri() {
    final label = issuer.isEmpty ? account : '$issuer:$account';
    return Uri(
      scheme: 'otpauth',
      host: 'totp',
      path: '/$label',
      queryParameters: {
        'secret': base32Encode(secret),
        if (issuer.isNotEmpty) 'issuer': issuer,
        if (algorithm != OtpAlgorithm.sha1) 'algorithm': algorithm.name.toUpperCase(),
        if (digits != 6) 'digits': '$digits',
        if (period != 30) 'period': '$period',
      },
    ).toString();
  }

  /// Code für einen Zeitpunkt.
  String codeAt(DateTime time) {
    final counter = time.millisecondsSinceEpoch ~/ 1000 ~/ period;
    final msg = ByteData(8)..setUint64(0, counter);
    final mac = _hmac(algorithm, secret, msg.buffer.asUint8List());
    final offset = mac.last & 0x0f;
    final bin =
        ((mac[offset] & 0x7f) << 24) |
        (mac[offset + 1] << 16) |
        (mac[offset + 2] << 8) |
        mac[offset + 3];
    var mod = 1;
    for (var i = 0; i < digits; i++) {
      mod *= 10;
    }
    return (bin % mod).toString().padLeft(digits, '0');
  }

  /// Sekunden bis zum nächsten Code.
  int secondsLeft(DateTime time) => period - (time.millisecondsSinceEpoch ~/ 1000) % period;
}

/// Code in zwei Hälften für die Anzeige: `123 456`.
String formatOtp(String code) {
  final half = code.length ~/ 2;
  return '${code.substring(0, half)} ${code.substring(half)}';
}

Uint8List _hmac(OtpAlgorithm alg, Uint8List key, Uint8List msg) {
  final (DartHashAlgorithm hash, int block) = switch (alg) {
    OtpAlgorithm.sha1 => (const DartSha1(), 64),
    OtpAlgorithm.sha256 => (const DartSha256(), 64),
    OtpAlgorithm.sha512 => (const DartSha512(), 128),
  };
  var k = key;
  if (k.length > block) k = Uint8List.fromList(hash.hashSync(k).bytes);
  final padded = Uint8List(block)..setAll(0, k);
  final inner = Uint8List(block + msg.length);
  final outerKey = Uint8List(block);
  for (var i = 0; i < block; i++) {
    inner[i] = padded[i] ^ 0x36;
    outerKey[i] = padded[i] ^ 0x5c;
  }
  inner.setAll(block, msg);
  final innerHash = hash.hashSync(inner).bytes;
  final outer = Uint8List(block + innerHash.length)
    ..setAll(0, outerKey)
    ..setAll(block, innerHash);
  return Uint8List.fromList(hash.hashSync(outer).bytes);
}

const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/// Base32 (RFC 4648), tolerant: Leerzeichen, Bindestriche, Kleinbuchstaben
/// und fehlendes Padding sind erlaubt.
Uint8List base32Decode(String input) {
  final clean = input.toUpperCase().replaceAll(RegExp(r'[\s\-=]'), '');
  if (clean.isEmpty) throw const FormatException('Kein Schlüssel eingegeben.');
  final out = BytesBuilder();
  var buffer = 0;
  var bits = 0;
  for (final ch in clean.split('')) {
    final v = _alphabet.indexOf(ch);
    if (v < 0) {
      throw FormatException('Ungültiges Zeichen „$ch“ im Schlüssel (erlaubt: A–Z, 2–7).');
    }
    buffer = (buffer << 5) | v;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.addByte((buffer >> bits) & 0xff);
    }
  }
  final bytes = out.toBytes();
  if (bytes.length < 10) throw const FormatException('Schlüssel ist zu kurz.');
  return bytes;
}

String base32Encode(List<int> data) {
  final sb = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final b in data) {
    buffer = (buffer << 8) | b;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      sb.write(_alphabet[(buffer >> bits) & 31]);
    }
  }
  if (bits > 0) sb.write(_alphabet[(buffer << (5 - bits)) & 31]);
  return sb.toString();
}
