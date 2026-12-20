import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'bip39_english.dart';

/// 24 Notfall-Wörter nach BIP-39: 256 Bit Zufall + 8 Bit Prüfsumme.
///
/// Die Wörter werden nur auf dem Bildschirm gezeigt und von Hand
/// abgeschrieben – nie gedruckt, nie gespeichert.
final class RecoveryPhrase {
  RecoveryPhrase._(this.words, this._entropy);

  static const wordCount = 24;
  static const entropyLength = 32;

  final List<String> words;
  final Uint8List _entropy;

  /// Die 256 Bit Zufall, aus denen der Wiederherstellungs-Schlüssel entsteht.
  Uint8List get entropy => _entropy;

  /// Wörter aus Entropie (z. B. bei der Einrichtung).
  static Future<RecoveryPhrase> fromEntropy(Uint8List entropy) async {
    if (entropy.length != entropyLength) {
      throw ArgumentError('Entropie muss $entropyLength Bytes lang sein.');
    }
    final checksum = (await Sha256().hash(entropy)).bytes.first;
    final bits = StringBuffer();
    for (final b in entropy) {
      bits.write(b.toRadixString(2).padLeft(8, '0'));
    }
    bits.write(checksum.toRadixString(2).padLeft(8, '0'));
    final s = bits.toString();
    final words = [
      for (var i = 0; i < wordCount; i++)
        bip39English[int.parse(s.substring(i * 11, i * 11 + 11), radix: 2)],
    ];
    return RecoveryPhrase._(List.unmodifiable(words), Uint8List.fromList(entropy));
  }

  /// Eingegebene Wörter prüfen (Wortliste + Prüfsumme).
  /// Wirft [FormatException] mit verständlicher Meldung.
  static Future<RecoveryPhrase> parse(String input) async {
    final words = input.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length != wordCount) {
      throw FormatException('Es braucht genau $wordCount Wörter (gefunden: ${words.length}).');
    }
    final bits = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final index = _index[words[i]];
      if (index == null) {
        throw FormatException('Wort ${i + 1} („${words[i]}“) ist nicht in der Liste.');
      }
      bits.write(index.toRadixString(2).padLeft(11, '0'));
    }
    final s = bits.toString();
    final entropy = Uint8List(entropyLength);
    for (var i = 0; i < entropyLength; i++) {
      entropy[i] = int.parse(s.substring(i * 8, i * 8 + 8), radix: 2);
    }
    final checksum = int.parse(s.substring(256, 264), radix: 2);
    final expected = (await Sha256().hash(entropy)).bytes.first;
    if (checksum != expected) {
      throw const FormatException('Prüfsumme stimmt nicht – ein Wort ist falsch.');
    }
    return RecoveryPhrase._(List.unmodifiable(words), entropy);
  }

  /// Entropie überschreiben, sobald sie nicht mehr gebraucht wird.
  void wipe() => _entropy.fillRange(0, _entropy.length, 0);

  static final Map<String, int> _index = {
    for (var i = 0; i < bip39English.length; i++) bip39English[i]: i,
  };

  @override
  String toString() => 'RecoveryPhrase(***)';
}
