# Minta

Passwort- und Dokumenten-Tresor, der **nur auf einem USB-Stick** liegt. Die App ist vollständig
offline: keine Cloud, keine INTERNET-Berechtigung und nichts Gespeichertes auf dem Handy.

- **Plattformen:** zuerst Android, danach Desktop, später iOS (Flutter)
- **Krypto:** Argon2id → XChaCha20-Poly1305, 24 Notfall-Wörter (BIP-39); Details und Grenzen in
  [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md)
- **Stand:** 0.10.0, Test-Build für Android. Echter Stick, Einrichtung, Entsperren (Argon2id,
  256 MiB), Passwörter, Notizen, 2FA-Codes (QR-Scan), Karten, Ausweise, gescannte Dokumente
  (Kantenerkennung, Geradeziehen, PDF-Export) und verschlüsselte Dateien. Sicherheitsnetz:
  Notfall-Wörter, Passwort ändern, Backup-Stick abgleichen (inkl. Dateien). Autofill in anderen
  Apps und Browsern (jedes Mal Stick + Passwort). Texterkennung gescannter Seiten (Tesseract, auf
  dem Gerät, durchsuchbar). Stick-Pflege: Prüfung aller Dateien, Backup-Erinnerung,
  Platzanzeige. Import aus anderen Passwort-Managern (CSV). Formatieren und das Speichern neuer Logins per Autofill fehlen noch.

## Entwickeln

```sh
flutter pub get
flutter analyze
flutter test
flutter run          # Android: echter Stick · Desktop (Debug): Simulation, Passwort minta-demo
flutter build apk --release
```

## Aufbau

```
lib/theme/           Farben + Schriften (hell/dunkel) aus dem Prototyp
lib/core/crypto/     VaultCrypto-Schnittstelle, Dart-Implementierung, SecretBytes
lib/core/vault/      Tresor-Kopf (vault.hdr), Einrichten/Entsperren, Notfall-Wörter
lib/core/security/   LockController: sperrt bei „Stick ab“ oder „App verlassen“
lib/core/storage/    StickMonitor/StickStorage: Android (SAF) + Simulation
lib/features/        Bildschirme: Stick anstecken/freigeben, Einrichtung, Entsperren, Tresor
android/…/StickPlugin.kt  USB-Erkennung und Dateizugriff (Kotlin)
```

Schriften: Inter, Space Grotesk und JetBrains Mono, alle unter der SIL Open Font License (siehe
`assets/fonts/`).
