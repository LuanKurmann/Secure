# Minta

Passwort- und Dokumenten-Tresor, der **nur auf einem USB-Stick** liegt. Die App ist vollständig
offline: keine Cloud, keine INTERNET-Berechtigung und nichts Gespeichertes auf dem Handy.

- **Plattformen:** zuerst Android, danach Desktop, später iOS (Flutter)
- **Krypto:** Argon2id → XChaCha20-Poly1305, 24 Notfall-Wörter (BIP-39); Details und Grenzen in
  [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md)
- **Stand:** M0 Grundgerüst. Die Stick-Anbindung ist noch simuliert, deshalb laufen nur Debug-Builds.

## Entwickeln

```sh
flutter pub get
flutter analyze
flutter test
flutter run          # Debug: „Tresor-Stick simulieren“, Passwort: minta-demo
```

## Aufbau

```
lib/theme/           Farben + Schriften (hell/dunkel) aus dem Prototyp
lib/core/crypto/     VaultCrypto-Schnittstelle, Dart-Implementierung, SecretBytes
lib/core/vault/      Tresor-Kopf (vault.hdr), Einrichten/Entsperren, Notfall-Wörter
lib/core/security/   LockController: sperrt bei „Stick ab“ oder „App verlassen“
lib/core/storage/    StickMonitor + VaultSource (heute Simulation)
lib/features/        Bildschirme: Stick anstecken, Entsperren, Tresor
```

Schriften: Inter, Space Grotesk und JetBrains Mono, alle unter der SIL Open Font License (siehe
`assets/fonts/`).
