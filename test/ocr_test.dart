import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/ocr/ocr_port.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault_files.dart';

void main() {
  group('Text aufräumen', () {
    test('Leerzeichen und Leerzeilen', () {
      expect(cleanOcrText('  Hallo   Welt  \n\n\n\nZeile 2 \r\n'), 'Hallo Welt\n\nZeile 2');
    });

    test('Silbentrennung am Zeilenende', () {
      expect(cleanOcrText('Die Versiche-\nrungsnummer lautet'), 'Die Versicherungsnummer\nlautet');
      expect(cleanOcrText('Versiche-\nrung'), 'Versicherung');
      // Großbuchstabe danach: echter Bindestrich (z. B. „Schweiz-\nAG“) bleibt.
      expect(cleanOcrText('Muster-\nAG'), 'Muster-\nAG');
      // Zahlen bleiben unberührt.
      expect(cleanOcrText('4711-\n12'), '4711-\n12');
    });

    test('leer bleibt leer', () => expect(cleanOcrText(' \n \n'), ''));
  });

  test('Text der Seite im JSON und in der Suche', () {
    const page = FileRef(id: 'a', name: 'Seite 1.jpg', mime: 'image/jpeg', size: 3, text: 'Prämie');
    expect(FileRef.fromJson(page.toJson()).text, 'Prämie');
    const unknown = FileRef(id: 'b', name: 'x.jpg', mime: 'image/jpeg', size: 3);
    expect(unknown.toJson().containsKey('text'), isFalse);
    expect(FileRef.fromJson(unknown.toJson()).text, isNull);
    expect(unknown.withText('').text, '');

    final now = DateTime.utc(2026);
    final doc = VaultEntry(
      id: 'd',
      kind: EntryKind.document,
      title: 'Scan',
      files: const [page],
      created: now,
      updated: now,
    );
    expect(doc.matches('prämie'), isTrue);
    expect(doc.matches('steuer'), isFalse);
  });
}
