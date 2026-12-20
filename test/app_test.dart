import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minta/app.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/vault_source.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_header.dart';

/// Wie die Simulation, aber mit Test-KDF (schnell).
final class _TestSource implements VaultSource {
  _TestSource(this.keys);
  final VaultKeys keys;
  VaultHeader? header;

  @override
  Future<VaultHeader> readHeader(StickInfo stick) async => header ??= (await keys.create(
    password: 'minta-demo',
    kdf: KdfParams.insecureTestOnly,
  )).header;
}

void main() {
  testWidgets('Ablauf: Stick anstecken → entsperren → Stick ab', (tester) async {
    final keys = VaultKeys(DartVaultCrypto());
    final monitor = FakeStickMonitor();
    final services = MintaServices(monitor: monitor, source: _TestSource(keys), keys: keys);
    addTearDown(services.dispose);

    await tester.pumpWidget(MintaApp(services: services));
    expect(find.text('USB-C-Stick anstecken'), findsOneWidget);

    await tester.tap(find.text('Tresor-Stick simulieren'));
    await tester.pumpAndSettle();
    expect(find.text('Tresor entsperren'), findsOneWidget);

    // Falsches Passwort.
    await tester.enterText(find.byType(TextField), 'falsch');
    await tester.runAsync(() async {
      await tester.tap(find.text('Entsperren'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(find.text('Passwort stimmt nicht.'), findsOneWidget);

    // Richtiges Passwort.
    await tester.enterText(find.byType(TextField), 'minta-demo');
    await tester.runAsync(() async {
      await tester.tap(find.text('Entsperren'));
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();
    expect(find.text('Passwörter'), findsOneWidget);

    // Stick ab → zurück zum Warte-Bildschirm.
    monitor.remove();
    // Kein pumpAndSettle: die Ringe auf dem Warte-Bildschirm pulsieren endlos.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('USB-C-Stick anstecken'), findsOneWidget);
  });
}
