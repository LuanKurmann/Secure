import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minta/app.dart';
import 'package:minta/core/autofill/autofill_port.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_repository.dart';

const _stick = StickInfo(id: 's', label: 'MINTA-TEST');

VaultEntry _entry(String id, EntryKind kind, String title, {Map<String, String>? fields}) =>
    VaultEntry(
      id: id,
      kind: kind,
      title: title,
      username: kind == EntryKind.password ? 'anna' : '',
      password: kind == EntryKind.password ? 'abc123' : '',
      notes: kind == EntryKind.note ? 'Erste Zeile\nZweite Zeile' : '',
      otp: kind == EntryKind.totp ? 'otpauth://totp/Dienst:anna?secret=JBSWY3DPEHPK3PXP' : '',
      fields: fields ?? const {},
      created: DateTime(2026),
      updated: DateTime(2026),
    );

/// Offener Tresor mit je einem Eintrag, ohne Umweg über Stick und Passwort-Maske.
Future<MintaServices> _open(WidgetTester tester, {AutofillPort? autofill}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final monitor = FakeStickMonitor();
  final storage = SimulatedStickStorage();
  final services = MintaServices(
    monitor: monitor,
    storage: storage,
    keys: VaultKeys(DartVaultCrypto()),
    kdf: KdfParams.insecureTestOnly,
    autofill: autofill,
    simulation: storage,
  );
  addTearDown(services.dispose);
  await tester.runAsync(() async {
    final created = await services.keys.create(password: 'x', kdf: KdfParams.insecureTestOnly);
    storage.preload(_stick.id, {VaultRepository.headerPath: created.header.serialize()});
  });
  await tester.pumpWidget(MintaApp(services: services));
  await tester.runAsync(() async {
    monitor.insert(_stick);
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump(const Duration(milliseconds: 600));
  await tester.enterText(find.byType(TextField), 'x');
  await tester.runAsync(() async {
    await tester.tap(find.text('Entsperren'));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await services.lock.contents!.insertAll([
      _entry('p', EntryKind.password, 'Router'),
      _entry('n', EntryKind.note, 'Keller'),
      _entry('o', EntryKind.totp, 'Dienst'),
      _entry('c', EntryKind.card, 'Visa', fields: {F.number: '4111111111111111', F.cvc: '123'}),
      _entry('i', EntryKind.identity, 'Ausweis', fields: {F.number: 'E12345678'}),
    ]);
  });
  await tester.pumpAndSettle();
  expect(find.byTooltip('Neu'), findsOneWidget);
  return services;
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Leiste: Reiter wechseln, bleibt auf Unterseiten, Zurück führt heim', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Passwörter'));
    expect(find.text('Router'), findsOneWidget);
    expect(find.text('Sicherheit'), findsOneWidget, reason: 'Leiste bleibt sichtbar');
    await _tap(tester, find.text('Router'));
    expect(find.text('Bearbeiten'), findsOneWidget);

    // Zurück: Detail → Liste → Tresor.
    await _back(tester);
    expect(find.text('Bearbeiten'), findsNothing);
    await _back(tester);
    expect(find.byTooltip('Neu'), findsOneWidget);

    // Kachel 2FA wechselt den Reiter; Zurück führt zum Tresor.
    await _tap(tester, find.text('2FA-Codes'));
    expect(find.text('Dienst'), findsOneWidget);
    expect(find.byTooltip('Neu'), findsNothing);
    await _back(tester);
    expect(find.byTooltip('Neu'), findsOneWidget);

    // Reiter öffnen auf ihrer ersten Seite.
    await _tap(tester, find.text('Passwörter'));
    await _tap(tester, find.text('Suche'));
    await _tap(tester, find.text('Tresor'));
    expect(find.byTooltip('Neu'), findsOneWidget);
  });

  testWidgets('Sperren räumt offene Sheets, Formulare und Meldungen weg', (tester) async {
    final services = await _open(tester);
    await _tap(tester, find.byTooltip('Neu'));
    expect(find.text('Neu hinzufügen'), findsOneWidget);
    services.lock.lock();
    await tester.pumpAndSettle();
    expect(find.text('Neu hinzufügen'), findsNothing);
    expect(find.text('Stick erkannt'), findsOneWidget);
  });

  testWidgets('Zurück schliesst zuerst das Formular', (tester) async {
    await _open(tester);
    await _tap(tester, find.byTooltip('Neu'));
    await _tap(tester, find.text('Notiz').last);
    expect(find.text('Neue Notiz'), findsOneWidget);
    expect(find.text('Sicherheit'), findsNothing, reason: 'Formular liegt über der Leiste');
    await _back(tester);
    expect(find.text('Neue Notiz'), findsNothing);
    expect(find.byTooltip('Neu'), findsOneWidget);
  });

  testWidgets('Schwaches Passwort: Hinweis, Liste, neues Passwort erst im Formular', (
    tester,
  ) async {
    final services = await _open(tester);
    await _tap(tester, find.text('1 schwaches Passwort · jetzt ersetzen'));
    expect(find.text('Schwache Passwörter'), findsOneWidget);
    await _tap(tester, find.text('Router'));
    expect(find.text('Schwach'), findsOneWidget);
    await _tap(tester, find.text('Neues Passwort generieren'));
    await _tap(tester, find.text('Übernehmen'));
    // Noch nicht gespeichert – das alte Passwort gilt, bis man „Speichern“ tippt.
    expect(find.text('Speichern'), findsOneWidget);
    expect(services.lock.contents!.byId('p')!.password, 'abc123');
    await tester.runAsync(() async {
      await tester.tap(find.text('Speichern'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(services.lock.contents!.byId('p')!.password, isNot('abc123'));
    expect(find.text('Schwach'), findsNothing);
  });

  testWidgets('Listen zeigen keine ganzen Karten- und Ausweisnummern', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Karten & Ausweise'));
    expect(find.text('•••• •••• •••• 1111'), findsOneWidget);
    expect(find.text('•••• ••78'), findsOneWidget);
    expect(find.textContaining('4111'), findsNothing);
    expect(find.textContaining('E1234'), findsNothing);

    await _tap(tester, find.text('Visa'));
    expect(find.text('123'), findsNothing);
    await _tap(tester, find.text('Anzeigen'));
    expect(find.text('4111 1111 1111 1111'), findsOneWidget);
    expect(find.text('123'), findsOneWidget);
  });

  testWidgets('Grosse Schrift: Hauptseiten laufen nicht über', (tester) async {
    await _open(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    for (final tab in ['Suche', '2FA', 'Sicherheit', 'Tresor']) {
      await _tap(tester, find.text(tab).last);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await _tap(tester, find.byTooltip('Neu'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Knöpfe sind für TalkBack eigene Knöpfe', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, find.byTooltip('Neu'));
    await _tap(tester, find.text('Dokument'));
    await tester.binding.handlePopRoute(); // Scanner (hier ohne Kamera) schliessen
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Foto importieren')),
      isSemantics(label: 'Foto importieren', isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('Sicherheit zeigt den Autofill-Stand bei jedem Öffnen neu', (tester) async {
    final port = FakeAutofillPort(current: AutofillStatus.off);
    await _open(tester, autofill: port);
    await _tap(tester, find.text('Sicherheit'));
    expect(find.text('Autofill'), findsOneWidget);
    await _tap(tester, find.text('Tresor'));
    port.current = AutofillStatus.on;
    await _tap(tester, find.text('Sicherheit'));
    expect(find.text('Autofill ist aktiv'), findsOneWidget);
  });
}
