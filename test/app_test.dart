import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minta/app.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/files/file_port.dart';
import 'package:minta/core/ocr/ocr_port.dart';
import 'package:minta/core/scan/scan_image.dart';
import 'package:minta/core/vault/bip39_english.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault_files.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_repository.dart';

typedef _Env = ({MintaServices services, FakeStickMonitor monitor, SimulatedStickStorage storage});

_Env _env({OcrPort? ocr}) {
  final keys = VaultKeys(DartVaultCrypto());
  final monitor = FakeStickMonitor();
  final storage = SimulatedStickStorage();
  final services = MintaServices(
    monitor: monitor,
    storage: storage,
    keys: keys,
    kdf: KdfParams.insecureTestOnly,
    simulation: storage,
    ocr: ocr,
  );
  return (services: services, monitor: monitor, storage: storage);
}

/// Echte Krypto läuft asynchron außerhalb der Fake-Zeit des Tests.
Future<void> _tapAndWait(WidgetTester tester, String label, {int ms = 600}) async {
  await tester.runAsync(() async {
    await tester.tap(find.text(label));
    await Future<void>.delayed(Duration(milliseconds: ms));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Wartet (echte Zeit), bis [finder] etwas findet – max. 10 s.
Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  }
  expect(finder, findsOneWidget);
}

void main() {
  testWidgets('Tresor-Stick: anstecken → entsperren → Stick ab', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);

    await tester.pumpWidget(MintaApp(services: e.services));
    expect(find.text('USB-C-Stick anstecken'), findsOneWidget);

    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();
    expect(find.text('Stick erkannt'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'falsch');
    await _tapAndWait(tester, 'Entsperren');
    await tester.pumpAndSettle();
    expect(find.text('Passwort stimmt nicht.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await _tapAndWait(tester, 'Entsperren', ms: 900);
    await tester.pumpAndSettle();
    expect(find.text('Passwörter'), findsOneWidget);

    e.monitor.remove();
    // Kein pumpAndSettle: die Ringe auf dem Warte-Bildschirm pulsieren endlos.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('USB-C-Stick anstecken'), findsOneWidget);
  });

  testWidgets('Neuer Stick: freigeben → einrichten → Wörter prüfen → offen', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MintaApp(services: e.services));

    await _tapAndWait(tester, 'Neuen Stick simulieren', ms: 100);
    expect(find.text('Stick freigeben'), findsWidgets);

    await _tapAndWait(tester, 'Stick auswählen', ms: 100);
    await tester.pumpAndSettle();
    expect(find.text('Neuen Tresor einrichten'), findsOneWidget);

    await tester.tap(find.text('Einrichten'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'kurz');
    await tester.pump();
    expect(find.textContaining('Zu kurz'), findsOneWidget);

    const pw = 'Mint Tee am Morgen 2026!';
    await tester.enterText(fields.at(0), pw);
    await tester.enterText(fields.at(1), pw);
    await tester.pump(); // Button wird erst nach dem nächsten Frame aktiv.
    await _tapAndWait(tester, 'Weiter', ms: 100);
    await _waitFor(tester, find.text('24 Notfall-Wörter'));

    await tester.ensureVisible(find.text('Wörter anzeigen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wörter anzeigen'));
    await tester.pump();

    // Wörter vom Bildschirm „abschreiben“.
    final words = <int, String>{};
    final mono = find.byWidgetPredicate((w) => w is Text && w.style?.fontFamily == 'JetBrainsMono');
    for (final (i, el) in mono.evaluate().indexed) {
      words[i + 1] = (el.widget as Text).data!;
    }
    expect(words.length, 24);

    await tester.ensureVisible(find.text('Alle 24 abgeschrieben'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle 24 abgeschrieben'));
    await tester.pumpAndSettle();
    expect(find.text('Kurz prüfen'), findsOneWidget);

    final hints = find.byType(TextField);
    for (var i = 0; i < 3; i++) {
      final field = tester.widget<TextField>(hints.at(i));
      final pos = int.parse(field.decoration!.hintText!.split(' ').last);
      await tester.enterText(hints.at(i), words[pos]!);
    }
    await tester.pump();
    await _tapAndWait(tester, 'Prüfen und speichern', ms: 100);
    await _waitFor(tester, find.text('Dein Tresor ist bereit'));

    final header = await e.storage.read(e.services.lock.stick!, VaultRepository.headerPath);
    expect(header, isNotNull);

    await tester.tap(find.text('Tresor öffnen'));
    await tester.pumpAndSettle();
    expect(find.text('Passwörter'), findsOneWidget);
  });

  testWidgets('Einträge: anlegen → ansehen → kopieren → sperren → wieder da', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });

    await tester.pumpWidget(MintaApp(services: e.services));
    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();

    Future<void> unlock() async {
      await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
      await tester.pump();
      await _tapAndWait(tester, 'Entsperren', ms: 300);
      await _waitFor(tester, find.byTooltip('Neu'));
    }

    await unlock();
    expect(find.text('0 Einträge'), findsOneWidget);
    expect(find.text('0 Dokumente'), findsOneWidget);

    // Anlegen über +
    await tester.tap(find.byTooltip('Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passwort'));
    await tester.pumpAndSettle();
    expect(find.text('Neues Passwort'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Hausbank');
    await tester.enterText(fields.at(1), 'luan@example.org');
    await tester.enterText(fields.at(2), 'Korrekt-Pferd-Batterie-42');
    await tester.enterText(fields.at(3), 'www.hausbank.example');
    await tester.pump();
    await _tapAndWait(tester, 'Speichern', ms: 300);
    await _waitFor(tester, find.text('Bearbeiten'));

    // Detail: Passwort verdeckt, Kopieren geht in die Zwischenablage.
    expect(find.text('Hausbank'), findsOneWidget);
    expect(find.text('Korrekt-Pferd-Batterie-42'), findsNothing);
    await tester.tap(find.byTooltip('Anzeigen'));
    await tester.pumpAndSettle();
    expect(find.text('Korrekt-Pferd-Batterie-42'), findsOneWidget);
    await tester.tap(find.byTooltip('Kopieren').last);
    await tester.pump();
    expect(clipboard, 'Korrekt-Pferd-Batterie-42');

    // Zurück zur Startseite: Zähler und „Zuletzt geändert“.
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('1 Eintrag'), findsOneWidget);
    expect(find.text('ZULETZT GEÄNDERT'), findsOneWidget);

    // Suche
    await tester.tap(find.text('Suche'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'haus');
    await tester.pumpAndSettle();
    expect(find.text('Passwort · luan@example.org · hausbank.example'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Korrekt');
    await tester.pumpAndSettle();
    expect(find.text('Nichts gefunden'), findsOneWidget);

    // Sperren und wieder entsperren: Eintrag liegt auf dem Stick.
    await tester.tap(find.byTooltip('Sperren'));
    await tester.pumpAndSettle();
    expect(find.text('Stick erkannt'), findsOneWidget);
    expect(find.text('Hausbank'), findsNothing);

    await unlock();
    expect(find.text('1 Eintrag'), findsOneWidget);
    expect(find.text('Hausbank'), findsOneWidget);

    // Zwischenablage wird nach 30 s geleert.
    await tester.pump(const Duration(seconds: 31));
    expect(clipboard, '');
  });

  testWidgets('Passwort vergessen: Notfall-Wörter → neues Passwort → offen', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    const stick = StickInfo(id: 'r', label: 'Mein Stick');
    final created = (await tester.runAsync(
      () => e.services.keys.create(password: 'vergessen', kdf: KdfParams.insecureTestOnly),
    ))!;
    e.storage.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});

    await tester.pumpWidget(MintaApp(services: e.services));
    await tester.runAsync(() async {
      e.monitor.insert(stick);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('Stick erkannt'), findsOneWidget);

    await tester.tap(find.text('Passwort vergessen? Notfall-Wörter verwenden'));
    await tester.pumpAndSettle();
    expect(find.text('Mit Notfall-Wörtern öffnen'), findsOneWidget);

    // Tippfehler wird markiert, Vorschlag ergänzt das Wort.
    final words = created.recovery.words;
    await tester.enterText(find.byType(TextField), 'xyzq ');
    await tester.pump();
    expect(find.textContaining('Unbekannt: Wort 1'), findsOneWidget);

    // Erstes Wort der Phrase, das sich über Vorschläge ergänzen lässt: kürzester
    // Anfang, der selbst kein Wort ist und das Wort unter den 4 Vorschlägen zeigt.
    String? partialOf(String word) {
      for (var n = 2; n < word.length; n++) {
        final p = word.substring(0, n);
        if (bip39English.contains(p)) continue;
        if (bip39English.where((w) => w.startsWith(p)).take(4).contains(word)) return p;
      }
      return null;
    }

    final chipWord = words.firstWhere((w) => partialOf(w) != null);
    await tester.enterText(find.byType(TextField), partialOf(chipWord)!);
    await tester.pump();
    expect(find.widgetWithText(ActionChip, chipWord), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, chipWord));
    await tester.pump();
    expect(find.textContaining(chipWord), findsWidgets);

    await tester.enterText(find.byType(TextField), '${words.first} ${words.skip(1).join(' ')}');
    await tester.pump();
    expect(find.text('24 / 24 Wörter'), findsOneWidget);
    await tester.ensureVisible(find.text('Tresor öffnen'));
    await tester.pumpAndSettle();
    await _tapAndWait(tester, 'Tresor öffnen', ms: 300);
    await _waitFor(tester, find.text('Neues Master-Passwort'));

    const pw = 'Neues Mint Passwort 2026!';
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), pw);
    await tester.enterText(fields.at(1), pw);
    await tester.pump();
    await tester.ensureVisible(find.text('Speichern und öffnen'));
    await tester.pumpAndSettle();
    await _tapAndWait(tester, 'Speichern und öffnen', ms: 500);
    await _waitFor(tester, find.text('Passwörter'));

    // Altes Passwort gilt nicht mehr, neues schon.
    final header = await e.services.repository.readHeader(stick);
    await tester.runAsync(() async {
      await expectLater(
        e.services.keys.unlockWithPassword(header, 'vergessen'),
        throwsA(isA<WrongCredentials>()),
      );
      await e.services.keys.unlockWithPassword(header, pw);
    });
  });

  testWidgets('2FA per Schlüssel und Karte mit verdeckter Nummer', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MintaApp(services: e.services));
    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.pump();
    await _tapAndWait(tester, 'Entsperren', ms: 300);
    await _waitFor(tester, find.byTooltip('Neu'));

    // 2FA-Code über „Schlüssel eingeben“.
    await tester.tap(find.byTooltip('Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2FA-Code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Beispiel-Dienst');
    await tester.ensureVisible(find.text('Schlüssel eingeben'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schlüssel eingeben'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'jbsw y3dp ehpk 3pxp');
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    final code = find.byWidgetPredicate(
      (w) => w is Text && RegExp(r'^\d{3} \d{3}$').hasMatch(w.data ?? ''),
    );
    expect(code, findsOneWidget);
    await _tapAndWait(tester, 'Speichern', ms: 300);
    await _waitFor(tester, find.text('Bearbeiten'));
    expect(code, findsOneWidget);
    final stored = e.services.lock.contents!.entries.single;
    expect(stored.kind, EntryKind.totp);
    expect(stored.otp, startsWith('otpauth://totp/'));
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();

    // Karte
    await tester.tap(find.byTooltip('Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karte'));
    await tester.pumpAndSettle();
    final f = find.byType(TextField);
    await tester.enterText(f.at(0), 'Testkarte');
    await tester.enterText(f.at(1), 'Max Muster');
    await tester.enterText(f.at(2), '4111111111111111');
    await tester.enterText(f.at(3), '1230');
    await tester.enterText(f.at(4), '123');
    await tester.pump();
    expect(find.text('Visa'), findsOneWidget);
    await _tapAndWait(tester, 'Speichern', ms: 300);
    await _waitFor(tester, find.text('Bearbeiten'));

    expect(find.text('•••• •••• •••• 1111'), findsOneWidget);
    expect(find.text('4111 1111 1111 1111'), findsNothing);
    expect(find.text('12/30'), findsWidgets);
    await tester.tap(find.text('•••• •••• •••• 1111'));
    await tester.pumpAndSettle();
    expect(find.text('4111 1111 1111 1111'), findsWidgets);
    final card = e.services.lock.contents!.entries.firstWhere((x) => x.kind == EntryKind.card);
    expect(card.field('number'), '4111111111111111');

    // Suche findet Inhaber, aber nie die Nummer.
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suche'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '4111');
    await tester.pumpAndSettle();
    expect(find.text('Nichts gefunden'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'muster');
    await tester.pumpAndSettle();
    expect(find.text('Testkarte'), findsOneWidget);
  });

  testWidgets('Datei und gescanntes Dokument: speichern, ansehen, als PDF exportieren', (
    tester,
  ) async {
    final e = _env(ocr: FakeOcrPort((_) => 'Versicherungsnummer 4711\nPrämie 2027'));
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final port = e.services.files as FakeFilePort;

    // Testbild: helles Blatt auf dunklem Grund.
    final photo = Rgb(300, 400);
    for (var y = 0; y < 400; y++) {
      for (var x = 0; x < 300; x++) {
        final paper = x > 40 && x < 260 && y > 50 && y < 350;
        final v = paper ? (y % 30 < 3 ? 30 : 230) : 40;
        photo.data.fillRange((y * 300 + x) * 3, (y * 300 + x) * 3 + 3, v);
      }
    }
    final jpg = encodeJpeg(photo);

    await tester.pumpWidget(MintaApp(services: e.services));
    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.pump();
    await _tapAndWait(tester, 'Entsperren', ms: 300);
    await _waitFor(tester, find.byTooltip('Neu'));

    // --- Datei ---
    await tester.tap(find.byTooltip('Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Datei'));
    await tester.pumpAndSettle();
    port.toPick.add(
      PickedFile(name: 'Vertrag.pdf', mime: 'application/pdf', data: Uint8List.fromList([1, 2, 3])),
    );
    await _tapAndWait(tester, 'Datei auswählen', ms: 100);
    await tester.pumpAndSettle();
    expect(find.text('Vertrag.pdf'), findsOneWidget);
    await _tapAndWait(tester, 'Speichern', ms: 300);
    await _waitFor(tester, find.text('Bearbeiten'));
    expect(find.text('Vertrag.pdf'), findsWidgets, reason: 'Titel = Dateiname');
    final fileEntry = e.services.lock.contents!.entries.single;
    expect(fileEntry.kind, EntryKind.file);
    final raw = await e.storage.read(
      e.services.lock.stick!,
      VaultFiles.pathOf(fileEntry.files.single.id),
    );
    expect(raw, isNotNull);

    // Export mit Bestätigung
    await tester.tap(find.byTooltip('Exportieren'));
    await tester.pumpAndSettle();
    expect(find.text('Unverschlüsselt exportieren?'), findsOneWidget);
    await _tapAndWait(tester, 'Exportieren', ms: 300);
    await tester.pumpAndSettle();
    expect(port.saved.single.data, [1, 2, 3]);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();

    // --- Dokument: Scanner öffnet sich (ohne Kamera), zurück, Foto importieren ---
    await tester.tap(find.byTooltip('Neu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dokument'));
    await tester.pump();
    await _tapAndWait(tester, 'Dokument', ms: 300); // Dialog-Schließen/Scanner-Start abwarten
    await _waitFor(tester, find.textContaining('Kamera'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Noch keine Seiten'), findsOneWidget);

    port.toPick.add(PickedFile(name: 'foto.jpg', mime: 'image/jpeg', data: jpg));
    await tester.ensureVisible(find.text('Foto importieren'));
    await tester.pumpAndSettle();
    await _tapAndWait(tester, 'Foto importieren', ms: 1500);
    await _waitFor(tester, find.text('Seite übernehmen'));
    await _tapAndWait(tester, 'Seite übernehmen', ms: 1500);
    await _waitFor(tester, find.text('1 Seite'));

    await _tapAndWait(tester, 'Speichern', ms: 500);
    await _waitFor(tester, find.text('Als PDF exportieren'));
    final doc = e.services.lock.contents!.entries.firstWhere((x) => x.kind == EntryKind.document);
    expect(doc.files, hasLength(1));
    expect(doc.title, startsWith('Scan '));
    // Erkannter Text: verschlüsselt im Index, durchsuchbar, im Detail sichtbar.
    expect(doc.files.single.text, 'Versicherungsnummer 4711\nPrämie 2027');
    expect(doc.matches('versicherungsnummer'), isTrue);
    await tester.ensureVisible(find.text('Text · Seite 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Versicherungsnummer 4711'), findsOneWidget);

    await tester.ensureVisible(find.text('Als PDF exportieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Als PDF exportieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportieren'));
    for (var i = 0; i < 60 && port.saved.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    expect(port.saved, hasLength(2), reason: 'PDF-Export fehlt');
    expect(port.saved.last.mime, 'application/pdf');
    expect(String.fromCharCodes(port.saved.last.data.take(8)), '%PDF-1.4');

    // Ältere Seite ohne Text → „Text erkennen“ holt es nach.
    await tester.runAsync(() async {
      final c = e.services.lock.contents!;
      final d = c.byId(doc.id)!;
      await c.upsert(d.copyWith(files: [d.files.single.withText(null)]));
    });
    await tester.pumpAndSettle();
    expect(find.text('Noch nicht erkannt.'), findsOneWidget);
    await tester.ensureVisible(find.text('Text erkennen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Text erkennen'));
    for (var i = 0; i < 60 && find.text('Noch nicht erkannt.').evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    }
    await tester.pumpAndSettle();
    expect(e.services.lock.contents!.byId(doc.id)!.files.single.text, startsWith('Versicherungs'));
    expect(find.text('Text erkennen'), findsNothing);
  });

  testWidgets('Stick-Pflege: Backup-Hinweis, Prüfung, Platz', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MintaApp(services: e.services));
    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.pump();
    await _tapAndWait(tester, 'Entsperren', ms: 300);
    await _waitFor(tester, find.byTooltip('Neu'));

    await tester.runAsync(() async {
      final now = DateTime.now();
      await e.services.lock.contents!.upsert(
        VaultEntry(
          id: 'a1',
          kind: EntryKind.note,
          title: 'Notiz',
          notes: 'x',
          created: now,
          updated: now,
        ),
      );
    });
    await _waitFor(tester, find.text('Noch kein Backup – jetzt abgleichen?'));

    await tester.tap(find.text('Noch kein Backup – jetzt abgleichen?'));
    await tester.pumpAndSettle();
    expect(find.text('Stick-Pflege'), findsOneWidget);
    expect(find.textContaining('frei von 32 GB'), findsOneWidget);

    await tester.ensureVisible(find.text('Prüfung starten'));
    await tester.pumpAndSettle();
    await _tapAndWait(tester, 'Prüfung starten', ms: 300);
    await _waitFor(tester, find.textContaining('Alles in Ordnung'));
    expect(find.textContaining('Davon Minta:'), findsOneWidget);
  });

  testWidgets('Import: CSV wählen → Vorschau → speichern → CSV löschen', (tester) async {
    final e = _env();
    addTearDown(e.services.dispose);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final port = e.services.files as FakeFilePort;

    await tester.pumpWidget(MintaApp(services: e.services));
    await _tapAndWait(tester, 'Tresor-Stick simulieren');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.pump();
    await _tapAndWait(tester, 'Entsperren', ms: 300);
    await _waitFor(tester, find.byTooltip('Neu'));

    await tester.tap(find.text('Sicherheit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('CSV importieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSV importieren'));
    await tester.pumpAndSettle();

    final csv = Uint8List.fromList(
      'name,url,username,password\nBank,https://bank.ch,anna,pw1\nMail,mail.ch,anna,pw2\n'
          .codeUnits,
    );
    port.toPick.add(PickedFile(name: 'export.csv', mime: 'text/csv', data: csv, token: 0));
    await _tapAndWait(tester, 'CSV-Datei auswählen', ms: 100);
    await tester.pumpAndSettle();
    expect(find.text('Erkannt: Chrome / Google'), findsOneWidget);
    expect(csv.every((b) => b == 0), isTrue, reason: 'CSV im Speicher überschrieben');

    await tester.ensureVisible(find.text('2 Einträge verschlüsselt speichern'));
    await tester.pumpAndSettle();
    await _tapAndWait(tester, '2 Einträge verschlüsselt speichern', ms: 300);
    await _waitFor(tester, find.text('2 Einträge importiert'));
    expect(
      e.services.lock.contents!.entries.map((x) => x.title),
      unorderedEquals(['Bank', 'Mail']),
    );

    await _tapAndWait(tester, 'CSV-Datei jetzt löschen', ms: 100);
    await tester.pumpAndSettle();
    expect(port.deleted, ['export.csv']);
    expect(find.textContaining('gelöscht'), findsOneWidget);
  });
}
