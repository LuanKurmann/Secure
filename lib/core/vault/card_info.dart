/// Hilfen für Zahlungskarten und Ausweise (rein lokal, keine Datenbank).
library;

enum CardBrand {
  visa('Visa'),
  mastercard('Mastercard'),
  amex('American Express'),
  maestro('Maestro'),
  other('');

  const CardBrand(this.label);
  final String label;

  static CardBrand of(String number) {
    final d = digitsOnly(number);
    if (d.isEmpty) return other;
    if (d.startsWith('4')) return visa;
    if (RegExp(r'^3[47]').hasMatch(d)) return amex;
    if (d.length >= 2) {
      final two = int.parse(d.substring(0, 2));
      if (two >= 51 && two <= 55) return mastercard;
    }
    if (d.length >= 4) {
      final four = int.parse(d.substring(0, 4));
      if (four >= 2221 && four <= 2720) return mastercard;
    }
    if (RegExp(r'^(50|5[6-9]|6)').hasMatch(d)) return maestro;
    return other;
  }
}

String digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

/// Prüfziffer (Luhn). Fängt Tippfehler in Kartennummern ab.
bool luhnValid(String number) {
  final d = digitsOnly(number);
  if (d.length < 12 || d.length > 19) return false;
  var sum = 0;
  for (var i = 0; i < d.length; i++) {
    var v = d.codeUnitAt(d.length - 1 - i) - 48;
    if (i.isOdd) {
      v *= 2;
      if (v > 9) v -= 9;
    }
    sum += v;
  }
  return sum % 10 == 0;
}

/// `4111111111111111` → `4111 1111 1111 1111` (Amex: 4-6-5).
String formatCardNumber(String number) {
  final d = digitsOnly(number);
  final groups = CardBrand.of(d) == CardBrand.amex ? [4, 6, 5] : [4, 4, 4, 4, 4];
  final out = <String>[];
  var i = 0;
  for (final g in groups) {
    if (i >= d.length) break;
    out.add(d.substring(i, (i + g).clamp(0, d.length)));
    i += g;
  }
  if (i < d.length) out.add(d.substring(i));
  return out.join(' ');
}

/// `•••• 1111`
String maskCardNumber(String number) {
  final d = digitsOnly(number);
  if (d.length < 4) return '••••';
  return '•••• ${d.substring(d.length - 4)}';
}

/// Ablaufdatum lesen: `MM/JJ`, `MM/JJJJ` (Karte, gilt bis Monatsende) oder
/// `TT.MM.JJJJ` (Ausweis). `null`, wenn unlesbar.
DateTime? parseExpiry(String text) {
  final t = text.trim();
  final card = RegExp(r'^(\d{1,2})\s*/\s*(\d{2}|\d{4})$').firstMatch(t);
  if (card != null) {
    final m = int.parse(card[1]!);
    var y = int.parse(card[2]!);
    if (y < 100) y += 2000;
    if (m < 1 || m > 12) return null;
    return DateTime(y, m + 1); // erster Tag nach Ablauf
  }
  final doc = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(t);
  if (doc != null) {
    final d = int.parse(doc[1]!);
    final m = int.parse(doc[2]!);
    final y = int.parse(doc[3]!);
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d + 1);
  }
  return null;
}

enum ExpiryState { ok, soon, expired, unknown }

/// „Bald“ = innerhalb von 60 Tagen.
ExpiryState expiryState(String text, {DateTime? now}) {
  final end = parseExpiry(text);
  if (end == null) return ExpiryState.unknown;
  final n = now ?? DateTime.now();
  if (!n.isBefore(end)) return ExpiryState.expired;
  if (end.difference(n).inDays <= 60) return ExpiryState.soon;
  return ExpiryState.ok;
}

/// Vorschläge für die Ausweisart.
const identityTypes = [
  'Identitätskarte',
  'Reisepass',
  'Führerausweis',
  'Krankenkassenkarte',
  'Aufenthaltstitel',
  'Mitgliedsausweis',
];
