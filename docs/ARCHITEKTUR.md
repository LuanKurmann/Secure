# Minta – Architektur & Sicherheitskonzept

Stand: 20.12.2026 · Status: Entwurf v0.1 (vor dem technischen Spike)

Minta ist ein lokaler Passwort-, Dokumenten- und Datei-Tresor. Alle Daten liegen
ausschließlich verschlüsselt auf einem USB-Stick. Das Handy (später auch Desktop)
ist nur das „Lesegerät“: Es speichert weder Daten noch Schlüssel.

Der klickbare Design-Prototyp liegt als Claude-Artefakt vor (Android hell/dunkel,
Logo-Varianten). Dieses Dokument beschreibt, wie er technisch umgesetzt wird.

---

## 1. Produktentscheidungen (aus der Design-Phase)

| Thema | Entscheidung |
|---|---|
| Plattformen | Android zuerst, danach Desktop (Windows/macOS/Linux) und iOS – eine Codebasis mit Flutter |
| Entsperren | Master-Passwort bei **jedem** Öffnen, keine Biometrie, kein gespeicherter Schlüssel auf dem Gerät |
| Sperren | Sofort beim Abziehen des Sticks **und** beim Verlassen der App |
| Backup | Zweiter Backup-Stick; Sync per Stick-Tausch in einem ausdrücklichen Sync-Modus (60-s-Fenster) |
| Notfall | 24 Notfall-Wörter **nur zum Abschreiben** (kein Druck, kein Export, keine Kopie) |
| Autofill | Android-Autofill-Dienst, jedes Einfüllen mit Master-Passwort + Stick, Prüfung von App-Signatur/Domain |
| Inhalte | Passwörter, 2FA (TOTP), Notizen, Karten & Ausweise, Dokumente (Scan + OCR), beliebige Dateien |
| Scanner | Mehrseitig, Kantenerkennung, OCR lokal, durchsuchbares PDF |
| Stick | Wird bei der Einrichtung **komplett formatiert** |
| Name / Look | „Minta“, Logo C (M im Schild), hell + Mint, dunkle Variante nach Systemeinstellung |

---

## 2. Bedrohungsmodell

**Wir schützen gegen:**

1. **Verlorener oder gestohlener Stick** – ohne Master-Passwort (oder Notfall-Wörter) nicht lesbar.
   Argon2id macht Offline-Raten teuer.
2. **Verlorenes oder gestohlenes Handy** – auf dem Handy liegt nichts Verwertbares.
3. **Andere Apps auf dem Handy** – Screenshots blockiert (`FLAG_SECURE`), Zwischenablage als
   „sensitiv“ markiert und nach 30 s geleert, Autofill nur nach Bestätigung (siehe §6).
4. **Manipulierter Stick** – jeder Block ist authentifiziert verschlüsselt (AEAD); veränderte
   Daten werden erkannt, nicht stillschweigend gelesen.
5. **Zukünftige Quantencomputer** – siehe Abschnitt 4.3.

**Wir schützen ausdrücklich nicht gegen** (ehrliche Grenzen):

- Ein bereits kompromittiertes Handy (Root-Malware, Keylogger, Bildschirm-Mitschnitt über
  Bedienungshilfen). Minta erkennt Root/Hooking-Indizien und warnt, kann aber nichts garantieren.
- Zwang („Gib mir dein Passwort“).
- **Rollback**: Wer eine alte Kopie des Sticks zurückspielt, erzeugt einen gültigen, älteren
  Tresor. Da das Handy bewusst nichts speichert, kann es das nicht sicher erkennen. Der
  Backup-Stick dient als zweiter Zeuge (Versionszähler wird verglichen).

---

## 3. Systemübersicht

```
┌──────────────────────── Flutter-App (Dart) ────────────────────────┐
│  UI (features/*)   ←→   LockController   ←→   VaultSession          │
│                               │                   │                 │
│                        StickMonitor          VaultCrypto            │
│                     (Plattform-Kanal)     (Krypto-Kern, s. 4.5)     │
└───────────────────────────────┼───────────────────┼─────────────────┘
                                │                   │
        Android: USB-Host-API (libaums) / SAF       │
        iOS:     Dateien-App (Security-scoped URL)  │
        Desktop: Dateisystem                        │
                                ▼                   ▼
                     ┌────── USB-Stick (formatiert) ──────┐
                     │  MINTA/vault.hdr   (Header, öffentl.)│
                     │  MINTA/objects/*.bin (verschlüsselt) │
                     └──────────────────────────────────────┘
```

---

## 4. Kryptografie

### 4.1 Schlüsselhierarchie

```
Master-Passwort ──Argon2id(salt_pw)──► KEK_pw ─┐
                                                ├─ entschlüsseln ─► VMK (Vault Master Key, 256 Bit, zufällig)
24 Notfall-Wörter ─Argon2id(salt_rec)─► KEK_rec ┘                       │
                                                                         ├─► Index-Schlüssel (HKDF)
                                                                         └─► je Objekt ein zufälliger DEK,
                                                                             mit VMK verpackt
```

- **VMK** wird bei der Einrichtung zufällig erzeugt und nie aus dem Passwort abgeleitet.
  Passwortwechsel = VMK neu verpacken, keine Neuverschlüsselung aller Daten.
- Der Header enthält zwei **Schlüssel-Slots** (Passwort, Notfall-Wörter); jeder enthält die
  mit dem jeweiligen KEK verschlüsselte VMK.
- Jedes Objekt (Eintrag, Dokument, Datei) hat einen eigenen **DEK**. So lässt sich später
  einzelnes Teilen umsetzen, ohne den Tresor offenzulegen.

### 4.2 Verfahren

| Zweck | Verfahren | Begründung |
|---|---|---|
| Passwort → Schlüssel | **Argon2id**, Ziel ≈ 1 s; Startwert 256 MiB · t=3 · p=1 auf dem Handy, 1 GiB auf dem Desktop; Parameter stehen im Header | Speicherhart, Stand der Technik (RFC 9106) |
| Verschlüsselung | **XChaCha20-Poly1305** (256 Bit, 192-Bit-Nonce) | Zufällige Nonces ohne Kollisionsrisiko, schnell ohne AES-Hardware |
| Schlüsselableitung | HKDF-SHA-512 | Getrennte Schlüssel für Index, Suche usw. |
| Integrität | AEAD-Tag pro Block + **BLAKE2b**-Hashliste im Index | BLAKE2b ist in der gewählten Bibliothek verfügbar (der Prototyp zeigt noch BLAKE3) |
| Post-Quanten | **ML-KEM-1024 + X25519** (hybrid), **ML-DSA-87 + Ed25519** (hybrid) | NIST FIPS 203/204, siehe 4.3 |

Jede Verschlüsselung bindet Zusatzdaten (AAD) an: Kontext mit Formatversion (z. B.
`minta/v1/object`), Tresor-ID, Objekt-ID und Objekt-Version. Damit lassen sich Blöcke nicht
zwischen Objekten oder Tresoren vertauschen, und eine alte Version kann nicht unbemerkt
zurückgespielt werden. Umgesetzt in `lib/core/vault/vault.dart`.

### 4.3 Was „post-quantum-sicher“ hier ehrlich bedeutet

- Die **gespeicherten Daten** sind symmetrisch mit 256-Bit-Schlüsseln verschlüsselt. Das gilt
  bereits als quantenresistent: Grovers Algorithmus halbiert die effektive Stärke höchstens auf 128 Bit.
- **Asymmetrische Verfahren** werden nur gebraucht, wo zwei Parteien Schlüssel austauschen:
  - Kopplung Haupt-Stick ↔ Backup-Stick und später Handy ↔ Desktop,
  - späteres Teilen von Einträgen mit anderen Personen,
  - Signatur des Tresor-Headers (Echtheit des Sticks).
  Genau dort setzen wir **hybrid** ML-KEM + X25519 bzw. ML-DSA + Ed25519 ein. Bricht eines der
  beiden Verfahren, schützt das andere weiter.
- **Folge für das Design:** Der Entsperr-Bildschirm zeigt im Prototyp „Schlüssel entkapseln
  (ML-KEM)“. Beim reinen Entsperren passiert das technisch nicht. Der Schritt wird ersetzt durch
  „Header-Signatur prüfen (ML-DSA + Ed25519)“.

### 4.4 Notfall-Wörter

- 24 Wörter, 256 Bit Zufall plus 8 Bit Prüfsumme (BIP-39-Verfahren). Die Prüfsumme erkennt Tippfehler.
- Wortliste: zunächst die offizielle englische BIP-39-Liste (2048 Wörter). Eine eigene
  **deutsche Liste** (2048 eindeutige, gut schreibbare Wörter, ersten 4 Buchstaben eindeutig)
  ist offen, der Prototyp zeigt deutsche Wörter.
- Die Wörter werden nur einmal angezeigt (Screenshots gesperrt, unscharf bis zum Aufdecken) und
  danach mit drei Stichproben geprüft. Es gibt keinen Druck, keinen Export und keine Kopie.
- **Passwort vergessen:** Die Wörter öffnen den Notfall-Slot. Danach muss sofort ein neues
  Master-Passwort gesetzt werden: Der Tresor-Schlüssel (VMK) wird mit neuem Salz neu verpackt,
  der Notfall-Slot bleibt unverändert. Die Eingabe prüft jedes Wort gegen die Liste und schlägt
  Wörter vor; die Tastatur lernt nichts (kein Autokorrektur-, kein Personalisierungs-Speicher).

### 4.5a Passwort ändern

- Nur der Passwort-Slot im Kopf ändert sich (neues Salz, neu verpackte VMK). Daten, DEKs und
  Notfall-Wörter bleiben gleich; es wird nichts umverschlüsselt.
- Ablauf: altes Passwort prüfen → neuen Kopf schreiben (tmp → fsync → umbenennen) → Kopf
  zurücklesen und Byte für Byte vergleichen. Kostet zwei Argon2id-Runden.
- Auf dem Backup-Stick gilt das alte Passwort, bis er abgeglichen wird.

### 4.5 Krypto-Kern: Dart jetzt, Rust als Ziel

| | Jetzt (Grundgerüst) | Ziel (vor Release) |
|---|---|---|
| Implementierung | `package:cryptography` (reines Dart) hinter der Schnittstelle `VaultCrypto` | Rust-Kern (RustCrypto: `argon2`, `chacha20poly1305`, `ml-kem`, `ml-dsa`, `x25519-dalek`, `ed25519-dalek`) über `flutter_rust_bridge` |
| Argon2id mit 256 MiB+ | zu langsam in Dart | nativ ≈ 1 s |
| Speicherschutz | Dart-GC kann Kopien anlegen, Löschen ist best effort | `zeroize`, `mlock`, Schlüssel verlassen den Rust-Speicher nie |
| ML-KEM / ML-DSA | nicht verfügbar (Schnittstelle vorbereitet) | verfügbar |

Die UI spricht nur mit `VaultCrypto`. Der Wechsel auf Rust ändert keine UI-Zeile.

---

## 5. Stick-Format v1

- Bei der Einrichtung wird der Stick sicher gelöscht (mit Zufallsdaten überschrieben) und als
  **FAT32** mit dem Label `MINTA` formatiert. FAT32 können alle Zielplattformen ohne
  Zusatztreiber lesen.
- Struktur:
  - `MINTA/vault.hdr` – Header: Magic `MINTAHD1`, danach JSON mit Format, Tresor-ID,
    KDF-Parameter und Schlüssel-Slots (Passwort, Notfall-Wörter), jeweils mit Salt. Er ist nicht
    geheim, und jeder Slot ist per AEAD authentifiziert. Die Header-Signatur
    (ML-DSA + Ed25519) folgt mit dem Rust-Kern (M1/M2).
  - `MINTA/objects/<zufällige ID>.bin` – verschlüsselte Objekte, auf Größenklassen aufgefüllt
    (4 KiB, 64 KiB, 1 MiB …), damit Dateigrößen wenig verraten.
  - `MINTA/index.bin` (umgesetzt) – `MINTAIX1` ‖ Version (u64) ‖ versiegelter Inhalt. Der Inhalt
    ist JSON mit allen Passwörtern und Notizen, vor dem Verschlüsseln aufgefüllt auf 16 KiB, 64 KiB,
    256 KiB oder 1 MiB, darüber auf ganze MiB. Die Version steht im Klartext, ist aber über die
    AAD gebunden. Kleine Einträge liegen bewusst vollständig im Index: Eine Datei ist einfacher
    absturzsicher zu halten als viele. Dokumente und Dateien kommen später als eigene Objekte.
- **Von außen sichtbar:** ein Ordner mit gleichförmigen Zufallsdateien. Namen, Typen und Anzahl der
  Passwörter bleiben verborgen. Ungefähre Datenmenge und Änderungszeitpunkte sind sichtbar.
- Schreiben ist absturzsicher: erst neue Objekte schreiben, dann den Index ersetzen
  (`index.bin.tmp` → fsync → umbenennen). Der Versionszähler wird erhöht. Eine Änderung gilt
  erst, wenn sie auf dem Stick steht; schlägt das Schreiben fehl, bleibt die App beim alten Stand.
- **Grenze:** Wer eine ältere `index.bin` zurückkopiert, setzt den Tresor auf einen alten Stand
  zurück. Erkennbar wird das erst mit einem zweiten Ort, dem Backup-Stick.

### 5.0 Dateien (`MINTA/objects/`)

- Jede Datei/Seite ist ein eigenes Objekt `MINTA/objects/<128-Bit-ID>.bin`:
  `MINTAOB1` ‖ versiegelt(Länge u64 ‖ Daten ‖ Füllnullen), eigener DEK, AAD bindet an Tresor + ID.
- Größenklassen: bis 1 MiB in 64-KiB-Schritten, darüber ganze MiB. Sichtbar bleibt die ungefähre
  Größe und Anzahl der Objekte, nicht Name, Typ oder Inhalt. Max. 64 MB pro Datei (alles im RAM).
- Objekte sind unveränderlich. Reihenfolge beim Speichern: erst Objekte schreiben, dann Index;
  beim Löschen erst Index, dann Objekte. Ein Absturz hinterlässt höchstens verwaiste Objekte,
  die der Abgleich aufräumt.

### 5.1 Backup-Stick (Sync-Modus)

- Start aus „Sicherheit → Jetzt abgleichen“ bei offenem Tresor. Der Schlüssel bleibt im
  Speicher, während der Haupt-Stick abgezogen ist. Jeder Stick-Wechsel hat **60 Sekunden**;
  läuft die Zeit ab, sperrt die App. Während der Android-Freigabe pausiert die Sperre beim
  Verlassen der App.
- Ablauf: Haupt-Stick ab → Backup-Stick an → prüfen:
  - leer oder kaputter Index → Kopf + Index des Haupt-Sticks werden geschrieben und gegengelesen;
  - anderer Tresor (fremde `vaultId`) → Abbruch, nichts wird überschrieben;
  - gleicher Tresor, älter oder gleich → wird überschrieben;
  - gleicher Tresor, **neuer** → Nachfrage. „Neueren Stand übernehmen“: Haupt-Stick wieder
    anstecken, sein Index wird ersetzt. „Diesen Stand behalten“: der Backup-Stick wird überschrieben.
- Der Kopf wird 1:1 kopiert, also gelten auf beiden Sticks dasselbe Passwort und dieselben Wörter.
- Dateien: Weil immer nur ein Stick steckt, werden vor dem Abziehen alle (verschlüsselten)
  Objekte des Haupt-Sticks in den Arbeitsspeicher gelesen. Auf dem Ziel werden fehlende Objekte
  geschrieben, dann Kopf und Index, dann nicht mehr benutzte Objekte gelöscht. Bei großen
  Tresoren braucht das entsprechend RAM und Zeit; ein schrittweiser Abgleich ist offen.
- **Grenze:** Auf beiden Sticks getrennt gemachte Änderungen werden nicht zusammengeführt; die
  höhere Version gewinnt bzw. der Mensch entscheidet. Zusammenführen pro Eintrag ist offen.

**Später (v2, optional):** Rohzugriff auf den Stick ohne Dateisystem über libaums. Dann sieht
der Stick überall wie reines Rauschen aus. Das funktioniert aber nicht mehr mit iOS und dem
Desktop-Dateisystem.

---

### 5.2 Stick-Pflege (0.9.0)

- **Backup-Datum:** steht verschlüsselt im Index (`meta.backupAt`, `meta.backupStick`). Der
  Backup-Stick bekommt es beim Abgleich; der erste Stick vermerkt es, sobald er nach dem Abgleich
  wieder steckt (neue Index-Version). Wird stattdessen gesperrt, erinnert Minta weiter – harmlos.
  Ab 30 Tagen ohne Backup (oder nie, sobald es Einträge gibt) erscheint ein Hinweis.
- **Prüfung:** Index neu lesen und mit dem offenen Stand vergleichen, jede verschlüsselte Datei
  lesen und entschlüsseln (AEAD erkennt jede Veränderung), Grösse vergleichen. Gemeldet werden
  fehlende und beschädigte Dateien je Eintrag sowie verwaiste Objekte und `.tmp`-Reste.
  Aufräumen löscht nur Verwaistes und Reste, **nie** beschädigte Dateien.
- **Platz:** `StatFs` auf dem Volume (nur Zahlen). Vor dem Speichern neuer Dateien prüft Minta,
  ob sie (aufgefüllt) plus 1 MiB Reserve passen. Unter 100 MB frei: Warnung auf der Startseite.
- Offen: beschädigte Dateien automatisch vom Backup-Stick zurückholen.

### 5.3 Import (0.10.0)

- CSV aus Bitwarden, 1Password, KeePass(XC), Chrome/Google/Edge, Firefox oder eigener Tabelle;
  Spalten werden über bekannte Namen zugeordnet, Trennzeichen `,` `;` Tab, UTF-8 oder Latin-1.
- 2FA-Spalten werden als `otpauth://` übernommen; Unlesbares landet in der Notiz statt verloren
  zu gehen. Bitwarden-Karten/-Identitäten (im CSV ohne Felder) werden übersprungen.
- Doppelte (gleiche Art, Titel, Benutzer, Domain, Passwort) werden übersprungen – auch gegenüber
  dem Tresor. Alles in **einer** neuen Index-Version.
- Die CSV liegt nur kurz im Speicher und wird direkt nach dem Lesen überschrieben. Danach bietet
  Minta an, die Datei auf dem Handy zu löschen (`DocumentsContract.deleteDocument` auf die eben
  gewählte Datei; geht nicht überall, z. B. bei manchen Cloud-Ordnern → Hinweis). Grenze: Flash-
  Speicher löscht nicht sicher; deshalb raten wir, die CSV nur kurz und lokal abzulegen.

## 6. Plattform-Integration

### Android (Priorität 1)
- **Stick-Erkennung** (`StickPlugin.kt`): Gemeldet werden eingehängte, entfernbare Volumes
  (Broadcasts + `StorageVolumeCallback`). Auf Handys mit SD-Karte zählt diese vorerst auch als
  „Stick“. Das ist ein offener Punkt. `USB_DEVICE_DETACHED` meldet „abgezogen“ sofort, noch bevor Android das Volume aushängt,
  und `LockController.lock()` sperrt.
- **Zugriff:** Lesen und Schreiben laufen über das Storage Access Framework. Der Zugriff wird einmal
  pro Stick erteilt (`OPEN_DOCUMENT_TREE`), und zwar nur für die oberste Ebene des Sticks.
  Android merkt sich diese Freigabe (persistierte URI-Berechtigung). Das ist das Einzige, was auf
  dem Handy bleibt: die Volume-ID des Sticks, keine Inhalte und keine Schlüssel. Geschrieben wird
  über `name.tmp` → fsync → umbenennen. Nach dem Schreiben des Tresor-Kopfs wird zur Gegenprobe
  zurückgelesen. **Formatieren** geht über SAF nicht.
  Dafür ist libaums (USB-Mass-Storage im Userspace, kein Root nötig) vorgesehen → **Spike**.
- **Schutz:** `FLAG_SECURE`, Tastatur ohne Lernen (`enableIMEPersonalizedLearning: false`),
  Zwischenablage mit `EXTRA_IS_SENSITIVE` (Android 13+), die nach 30 s geleert wird (umgesetzt).
- **Autofill (umgesetzt, 0.7.0):** eigener `AutofillService` (`MintaAutofillService.kt`). Er
  kennt keine Daten: Er sucht nur die Login-Felder (Autofill-Hinweise, HTML-Attribute,
  Eingabetyp, Feldnamen – nie Feldinhalte) und bietet „Mit Minta ausfüllen“ an. Ein Tippen öffnet
  `AutofillActivity` mit eigener Flutter-Engine (Einstieg `autofillMain`): Stick → Master-Passwort
  → Login wählen. Danach füllt Android die Felder, Minta sperrt sofort und die Engine wird
  verworfen. Verlassen des Dialogs sperrt wie überall.
  - **Zuordnung:** Eine Web-Domain zählt nur aus bekannten Browsern (Liste in
    `autofill_port.dart`) und nur bei gleicher registrierbarer Domain (`login.bank.ch` ~
    `bank.ch`). Jede andere App kann eine beliebige Domain vorgeben – dort zählt nur eine
    Verknüpfung, die der Nutzer selbst bestätigt hat (Paketname, im Eintrag als `apps`
    verschlüsselt gespeichert, im Detail entfernbar). Namensähnlichkeit ergibt nur „vielleicht
    passend“ mit Rückfrage, die den Paketnamen zeigt.
  - **Grenzen (ehrlich):** keine Prüfung der App-Signatur (eine nachgebaute App mit gleichem
    Paketnamen lässt sich nur installieren, wenn das Original fehlt), keine Digital Asset Links
    (bräuchte Internet). Jedes Ausfüllen und Speichern braucht Argon2id (≈ 4 s).
  - **Neue Logins speichern (0.11.0):** Die Antwort auf eine Ausfüll-Anfrage enthält `SaveInfo`
    (Passwortfeld Pflicht, Benutzerfeld optional, `FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE`). Tippt der
    Nutzer ein Passwort ein, das nicht aus Minta stammt, fragt Android nach dem Absenden „In Minta
    speichern?“. Erst dann liest `onSaveRequest` die Feldinhalte, legt sie nur im Arbeitsspeicher
    ab (`PendingSave`: zufälliges Token, einmal abholbar, verfällt nach 5 min – nie in einem
    Intent) und öffnet `AutofillActivity` im Speichermodus. Das Passwort geht erst nach Stick +
    Master-Passwort an Dart (`saveData`). Der Dienst startet die Activity direkt
    (`startActivity` mit `NEW_TASK`) statt über einen IntentSender: Den sendet ab Android 14 die
    fremde App, und Android blockierte den Start als Hintergrundstart (0.11.1, im Emulator-Test
    gefunden). Der Dialog schlägt vor: bestehenden Login der gleichen
    Seite/App mit gleichem Benutzer aktualisieren, sonst neu anlegen (Titel = Domain bzw.
    App-Name; Webseite nur aus Browsern; App-Verknüpfung abschaltbar). Steht genau dieser Login
    schon drin, zeigt Minta „Schon gespeichert“. Danach sofort gesperrt. Grenze: Kotlin-Strings
    lassen sich nicht überschreiben; sie liegen bis zur Speicherbereinigung im Prozess.
- **Texterkennung (umgesetzt, 0.8.0):** Tesseract 5 über Tesseract4Android (Apache 2.0, von
  JitPack, im Gradle-Build auf genau diese Gruppe beschränkt), Sprachmodelle `tessdata_fast`
  Deutsch + Englisch in der App (`assets/tessdata`, unkomprimiert). Kein Google, kein Netz. Die
  Modelle werden einmalig in `noBackupFilesDir/ocr` kopiert (keine Nutzerdaten); das Seitenbild
  geht nur als Bytes im Speicher an Tesseract. Die Erkennung startet, sobald eine Seite
  hinzukommt, und läuft im Hintergrund; der Text wird beim Speichern an die Seite gehängt
  (`FileRef.text`, verschlüsselt im Index) und von der Suche gefunden. Ältere Seiten:
  „Text erkennen“ im Dokument. Grenze: Handschrift und schräge/schwache Fotos erkennt Tesseract
  schlecht.
- **Scanner:** Bild direkt aus dem CameraX-Datenstrom (YUV, 4K-Vorgabe) – es entsteht keine
  Datei auf dem Handy. Verarbeitung in reinem Dart in Isolaten: YUV→RGB mit Drehung,
  Blatterkennung (verkleinern, Otsu-Schwelle, größte helle Fläche, Extrempunkte der Diagonalen),
  perspektivisches Geradeziehen (Homographie, bilinear, max. 2400 px), Filter „Dokument“
  (Hintergrund-Helligkeit je 16-px-Zelle schätzen → Papier weiß, Schrift kräftig), „Farbe“,
  „Original“. Ecken lassen sich von Hand verschieben. Seiten werden als JPEG gespeichert.
  Texterkennung (OCR) folgt.
- **Dateien:** Import über `ACTION_OPEN_DOCUMENT`, Export über `ACTION_CREATE_DOCUMENT`
  (`FilePort.kt`), nur auf ausdrücklichen Wunsch und mit Warnhinweis „unverschlüsselt“.
  Während dieser Dialoge sperrt das Verlassen der App nicht (`LockController.whileExternal`);
  das Abziehen des Sticks sperrt weiterhin sofort. PDF-Export mit eigenem Mini-PDF-Schreiber
  (JPEG-Seiten, keine Metadaten).
- **QR-Codes (2FA):** Kamera-Plugin `camera` (CameraX) + `zxing2` (reines Dart, kein Google-Dienst,
  kein Modell-Download). Ausgewertet wird nur der Helligkeitskanal, alle 250 ms in einem eigenen
  Isolate; Bilder werden nie gespeichert. Die Kamera-Berechtigung fragt Android beim ersten Scannen.
  Vom Plugin mitgebrachte Berechtigungen (`RECORD_AUDIO`, Speicher, `ACCESS_NETWORK_STATE`) werden im
  Manifest per `tools:node="remove"` entfernt, `INTERNET` vorsorglich ebenso.
- **Netzwerk:** Die App fordert **keine** `INTERNET`-Berechtigung an. Damit ist technisch
  ausgeschlossen, dass Daten abfließen. Geprüft bei jedem Build mit `aapt2 dump permissions`.

### iOS (später)
- Kein automatisches Erkennen eines Sticks. Der Nutzer wählt den Ordner einmal in der Dateien-App
  (Security-scoped Bookmark). Formatieren ist in der App nicht möglich, der Stick muss an Android
  oder am Desktop eingerichtet werden.
- Autofill über die AutoFill-Credential-Provider-Extension.

### Desktop (später)
- Direkter Dateisystemzugriff, Erkennung über Laufwerksereignisse. Argon2id mit 1 GiB.

---

## 7. App-Architektur (Flutter)

```
lib/
  main.dart, app.dart          Einstieg, Theme, Bildschirmwechsel
  theme/                       Design-Tokens aus dem Prototyp (hell/dunkel), Schriften, Icons
  widgets/minta_ui.dart        gemeinsame Bausteine (Karten, Knöpfe, Balken, Meldungen)
  features/vault/vault_shell   untere Leiste: je Reiter ein eigener Navigator; Formulare,
                               Scanner und Blätter liegen in einem äusseren Navigator darüber.
                               Sperren entfernt beide samt Meldungen aus dem Baum.
  core/crypto/                 VaultCrypto-Schnittstelle + Dart-Implementierung, SecretBytes
  core/vault/                  Header-Format, Einrichten/Entsperren, Notfall-Wörter
  core/security/               LockController (Sperren bei App-Wechsel/Stick ab)
  core/storage/                StickMonitor (Plattform-Schnittstelle + Simulation)
  features/connect|unlock|vault  Bildschirme
test/                          Unit- und Widget-Tests
```

- Die Zustandsverwaltung ist bewusst schlicht (`ChangeNotifier`, ohne Zusatzpaket), damit es
  wenig Abhängigkeiten gibt. Jede Abhängigkeit ist Angriffsfläche.
- Abhängigkeiten im Grundgerüst: nur `cryptography`. Neue Pakete nur nach Prüfung
  (Maintainer, Berechtigungen, keine Netzwerkzugriffe).

---

## 8. Roadmap

| Meilenstein | Inhalt | Ergebnis |
|---|---|---|
| **M0 Grundgerüst** ✅ | Flutter-Projekt, Theme, Header-Format, Krypto-Schnittstelle, Tests, `FLAG_SECURE` | dieser Stand |
| **M1 Spike** 🔄 | Auf echtem Android-Gerät: Stick erkennen, lesen/schreiben (SAF), formatieren (libaums), Argon2id-Benchmark, Rust-Kern mit ML-KEM/ML-DSA | Go/No-go der Technik |
| **M2 Tresor-Kern** | Objekte, Index, Passwortwechsel, Notfall-Wörter, Backup-Sync, Rust-Kern produktiv | lauffähiger Tresor |
| **M3 Android-App** | Alle Prototyp-Bildschirme, Scanner + OCR, 2FA, Autofill | interne Beta |
| **M4 Härtung** | Externes Sicherheits-Review, Fuzzing des Formats, Reproducible Builds | Release Android |
| **M5** | Desktop, danach iOS | |

### 7.1 Eintragsarten (ab 0.5.0)

| Art | Inhalt | verdeckt / nie durchsucht |
|---|---|---|
| Passwort | Benutzer, Passwort, Webseite, optional 2FA | Passwort, 2FA |
| Notiz | Text | – |
| 2FA-Code | `otpauth://totp/…` (RFC 6238, SHA-1/256/512, 6–8 Stellen) | Schlüssel |
| Karte | Inhaber, Nummer (Luhn-Prüfung, Kartenart), Ablauf, CVC, PIN | Nummer, CVC, PIN |
| Ausweis | Art, Name, Nummer, Geburtsdatum, Ausstellung, Ablauf, Behörde | Nummer |
| Dokument | gescannte Seiten (JPEG-Objekte), Notiz | Seiten |
| Datei | beliebige Dateien (Objekte) mit Name und Typ | Inhalt |

- 2FA wird als `otpauth://`-URI gespeichert, damit ein späterer Export mit anderen Apps kompatibel ist.
  HOTP und Google-Authenticator-Sammelexporte (`otpauth-migration://`) werden noch abgelehnt.
- Karten und Ausweise zeigen „läuft bald ab“ (≤ 60 Tage) bzw. „abgelaufen“.
- Ältere App-Versionen kennen die neuen Arten nicht: Ein mit 0.5 beschriebener Stick sollte
  nicht mehr mit 0.4 geöffnet werden.

## 9. Offene Fragen

1. Deutsche Notfall-Wortliste erstellen oder Englisch (BIP-39) belassen?
2. Argon2id-Parameter auf schwachen Handys: Mindestwert 256 MiB ok, oder 128 MiB erlauben?
   *Messwert (Test 3, Pixel 10a, reines Dart, 256 MiB, t=3): 3,9 s fürs Entsperren.* Das ist
   tragbar. Mit dem Rust-Kern lassen sich die Parameter neu kalibrieren (Ziel: etwa 1–2 s).
3. Lizenz des Projekts (Open Source würde ein externes Review stark erleichtern).
