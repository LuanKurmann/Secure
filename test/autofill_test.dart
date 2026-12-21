import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minta/app.dart';
import 'package:minta/core/autofill/autofill_match.dart';
import 'package:minta/core/autofill/autofill_port.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault.dart';

VaultEntry _login(String id, String title, {String url = '', List<String> apps = const []}) {
  final now = DateTime.utc(2026, 12, 21);
  return VaultEntry(
    id: id,
    kind: EntryKind.password,
    title: title,
    username: '$id@example.ch',
    password: 'pw-$id',
    url: url,
    apps: apps,
    created: now,
    updated: now,
  );
}

void main() {
  group('Domains', () {
    test('registrierbare Domain', () {
      expect(registrableDomain('login.bank.ch'), 'bank.ch');
      expect(registrableDomain('www.example.co.uk'), 'example.co.uk');
      expect(registrableDomain('a.b.example.com.au'), 'example.com.au');
      expect(registrableDomain('bank.ch'), 'bank.ch');
    });

    test('gleiche Seite, aber keine Täuschung über Teilstrings', () {
      expect(sameSite('login.bank.ch', 'bank.ch'), isTrue);
      expect(sameSite('bank.ch.evil.com', 'bank.ch'), isFalse);
      expect(sameSite('mybank.ch', 'bank.ch'), isFalse);
    });
  });

  group('Zuordnung', () {
    final bank = _login('a', 'Bank', url: 'https://www.bank.ch/login');
    final mail = _login('b', 'Mail', url: 'mail.example.org', apps: ['org.example.mail']);
    final other = _login('c', 'Forum', url: 'forum.net');

    test('Browser: Domain zählt', () {
      const r = AutofillRequest(packageName: 'com.android.chrome', webDomain: 'ebanking.bank.ch');
      final m = matchEntries([bank, mail, other], r);
      expect(m.sure, [bank]);
      expect(m.others, containsAll([mail, other]));
    });

    test('App gibt fremde Domain vor: nie „passend“', () {
      const r = AutofillRequest(packageName: 'com.evil.game', webDomain: 'bank.ch');
      expect(matchLevel(bank, r), isNot(MatchLevel.sure));
    });

    test('App: nur bestätigte Verknüpfung ist sicher, Namensähnlichkeit „vielleicht“', () {
      const linked = AutofillRequest(packageName: 'org.example.mail');
      expect(matchLevel(mail, linked), MatchLevel.sure);
      const similar = AutofillRequest(packageName: 'ch.bank.mobile');
      expect(matchLevel(bank, similar), MatchLevel.maybe);
      expect(matchLevel(other, similar), MatchLevel.none);
    });

    test('Browser-Verknüpfung zählt nicht', () {
      final weird = _login('d', 'X', apps: ['com.android.chrome']);
      const r = AutofillRequest(packageName: 'com.android.chrome');
      expect(matchLevel(weird, r), isNot(MatchLevel.sure));
    });

    test('nur Logins, keine Notizen', () {
      final now = DateTime.utc(2026);
      final note = VaultEntry(
        id: 'n',
        kind: EntryKind.note,
        title: 'Bank',
        created: now,
        updated: now,
      );
      const r = AutofillRequest(packageName: 'com.android.chrome', webDomain: 'bank.ch');
      final m = matchEntries([note, bank], r);
      expect([...m.sure, ...m.maybe, ...m.others], [bank]);
    });
  });

  test('Verknüpfte Apps bleiben im JSON erhalten', () {
    final e = _login('a', 'Bank', apps: ['ch.bank.mobile']);
    final back = VaultEntry.fromJson(e.toJson());
    expect(back.apps, ['ch.bank.mobile']);
    expect(VaultEntry.fromJson(_login('b', 'X').toJson()).apps, isEmpty);
  });

  testWidgets('Autofill-Dialog: entsperren → bestätigen → merken → ausfüllen → gesperrt', (
    tester,
  ) async {
    final monitor = FakeStickMonitor();
    final storage = SimulatedStickStorage();
    final port = FakeAutofillPort();
    const request = AutofillRequest(
      packageName: 'ch.bank.mobile',
      appLabel: 'Bank Mobile',
      webDomain: 'bank.ch',
    );
    final services = MintaServices(
      monitor: monitor,
      storage: storage,
      keys: VaultKeys(DartVaultCrypto()),
      kdf: KdfParams.insecureTestOnly,
      simulation: storage,
      autofill: port,
      autofillRequest: request,
    );
    addTearDown(services.dispose);

    await tester.pumpWidget(MintaApp(services: services));
    expect(find.text('Ausfüllen für Bank Mobile'), findsOneWidget);
    expect(find.text('bank.ch (Angabe der App)'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Tresor-Stick simulieren'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.runAsync(() async {
      await tester.tap(find.text('Entsperren'));
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();
    expect(find.text('Noch keine Logins'), findsOneWidget);

    await tester.runAsync(() async {
      final c = services.lock.contents!;
      await c.upsert(_login('a', 'Bank', url: 'bank.ch'));
      await c.upsert(_login('b', 'Forum', url: 'forum.net'));
    });
    await tester.pumpAndSettle();
    expect(find.text('Vielleicht passend'), findsOneWidget);
    expect(find.text('Weitere Logins'), findsOneWidget);

    // Nicht bestätigt → Rückfrage mit Paketname.
    await tester.tap(find.text('Bank'));
    await tester.pumpAndSettle();
    expect(find.text('Wirklich ausfüllen?'), findsOneWidget);
    expect(find.text('ch.bank.mobile'), findsOneWidget);

    await tester.tap(find.text('Ausfüllen'));
    // Speichern läuft mit echter Krypto: abwechselnd pumpen und echt warten.
    for (var i = 0; i < 50 && port.filled == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    }
    await tester.pumpAndSettle();

    expect(port.filled?.username, 'a@example.ch');
    expect(port.filled?.password, 'pw-a');
    // Danach sofort gesperrt.
    expect(services.lock.vault, isNull);

    // Verknüpfung liegt verschlüsselt auf dem Stick: erneut entsperren und prüfen.
    await tester.enterText(find.byType(TextField), SimulatedStickStorage.demoPassword);
    await tester.runAsync(() async {
      await tester.tap(find.text('Entsperren'));
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();
    expect(find.text('Passend'), findsOneWidget);
    expect(services.lock.contents!.byId('a')!.apps, ['ch.bank.mobile']);

    await tester.tap(find.text('Abbrechen'));
    await tester.pump();
    expect(port.cancelled, isTrue);
  });
}
