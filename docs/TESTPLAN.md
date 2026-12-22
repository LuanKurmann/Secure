# Minta – Testplan Handy (Stand 0.12.0)

Gilt für die neueste Test-APK (enthält Test 4–10). Nur Testdaten verwenden, bis Phase 6 geklappt hat.

Spalte **Emu** – lässt sich der Schritt später auf einem Android-Emulator automatisieren?
- **A** = ja, automatisch
- **T** = teilweise (Emulator-Ersatz nötig, z. B. SD-Karte statt USB-Stick, Testbild statt Kamera)
- **H** = nur auf echter Hardware sinnvoll

## Vorbereitung

- Zwei USB-C-Sticks (Haupt-Stick mit Tresor, zweiter leer oder mit anderen Dateien)
- Zettel mit den 24 Notfall-Wörtern
- Am PC eine Webseite mit Test-QR-Code (TOTP-Demo)
- APK über die alte Version installieren (Tresor bleibt erhalten)

## Phase 1 – Grundlagen und Berechtigungen

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 1 | Haupt-Stick anstecken, entsperren | Stick erkannt, Tresor offen; Entsperr-Zeit unter Sicherheit → Technik notieren | T (Zeit: H) |
| 2 | Android-Einstellungen → Minta → Berechtigungen | Nur Kamera | A |
| 3 | Minta verlassen (Home) und zurück | Gesperrt | A |

## Phase 2 – 2FA, Karten, Ausweise

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 4 | + → 2FA-Code → QR-Code scannen | Erlaubnis-Dialog sperrt nicht; Titel/Konto vorbefüllt; Code läuft; Webseite akzeptiert Code | T |
| 5 | + → 2FA-Code → Schlüssel mit Leerzeichen/Kleinbuchstaben | Funktioniert | A |
| 6 | Login bearbeiten → 2FA hinzufügen | Auch in Liste „2FA“ | A |
| 7 | Kamera-Berechtigung entziehen → QR scannen | Verständliche Meldung, Schlüssel-Eingabe geht | A |
| 8 | Karte anlegen | Gruppierung, Kartenart, „Prüfziffer stimmt nicht“, verdeckte Nummer, Ablaufhinweis ≤ 60 Tage | A |
| 9 | Ausweis anlegen | Art-Chips, Datum mit Punkten, Ablaufhinweis | A |
| 10 | Suche | Findet Inhaber/Namen, nie Karten-/Ausweisnummern | A |

## Phase 3 – Scanner und Dokumente

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 11 | + → Dokument, Blatt auf dunklem Untergrund | Kamera sofort offen; Ecken sitzen? | H (Ablauf: T) |
| 12 | Filter, Drehen, „Seite übernehmen“ | Funktioniert | A |
| 13 | Mehrere Seiten, Licht-Knopf, Fertig → Speichern; Blatt auf hellem Tisch | Schärfe, Lesbarkeit, Dauer notieren | H |
| 14 | Detail: wischen, Vollbild mit Zoom | Funktioniert | A |
| 15 | Als PDF exportieren | Warnung „unverschlüsselt“; Dateiauswahl sperrt nicht; PDF in anderer App lesbar | T |
| 16 | Bearbeiten: Seite entfernen/verschieben, nachscannen, Foto importieren | Funktioniert | T |

## Phase 3b – Texterkennung

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 16a | Brief mit klarer Schrift scannen, Seite übernehmen | Unter den Seiten „Text wird erkannt …“, verschwindet nach wenigen Sekunden | T |
| 16b | Speichern → Dokument | Karte „Text · Seite 1“ mit dem Text; Antippen klappt auf; Kopieren-Knopf | T |
| 16c | Startseite: nach einem Wort aus dem Brief suchen | Dokument wird gefunden | A |
| 16d | Dokument aus Test 6 (vor 0.8) öffnen | „Noch nicht erkannt.“ + „Text erkennen“ → Text erscheint | T |
| 16e | Erkennungsqualität: Rechnung, Kleingedrucktes, schräges Foto, Handschrift | Notieren, Dauer pro Seite notieren | H |

## Phase 4 – Dateien

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 17 | + → Datei, mehrere wählen, Foto ansehen, exportieren | Funktioniert | T |
| 18 | Datei > 64 MB | Mit Hinweis übersprungen | T |
| 19 | Stick während Scan/Import abziehen | Sofort gesperrt | T |

## Phase 5 – Autofill

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 20 | Sicherheit → „Minta als Autofill wählen“ | Minta sperrt (gewollt); danach „Autofill ist aktiv“ | A |
| 21 | Chrome: Autofill-Dienste → „Autofill mit einem anderen Dienst“ | Nur falls kein Vorschlag kommt | A |
| 22 | Login-Seite in Chrome, Feld antippen | „Mit Minta ausfüllen“ | A |
| 23 | Antippen → Stick + Passwort → Login unter „Passend“ | Felder gefüllt, Minta gesperrt | T |
| 24 | Login mit falscher Adresse wählen | Rückfrage „Wirklich ausfüllen?“ | T |
| 25 | In einer App ausfüllen, „Für diese App merken“ | Nächstes Mal „Passend“; im Eintrag „Ausfüllen in App“ | T |
| 26 | Abbrechen / Zurück; Stick im Dialog abziehen | Nichts ausgefüllt; gesperrt | T |
| 27 | Apps ohne Vorschlag, zweistufige Logins | Notieren | H (echte Apps) |
| 27k | In Chrome auf einer Seite neu anmelden (Passwort selbst eintippen), absenden | Android fragt „In Minta speichern?“ | A |
| 27l | „Speichern“ → Stick + Passwort | „Login speichern“ mit Domain als Titel, Benutzer + Passwort vorausgefüllt | T |
| 27m | „Verschlüsselt speichern“ | Minta gesperrt; Eintrag danach in Minta mit Webseite | T |
| 27n | Gleiche Seite, neues Passwort eintippen | Vorschlag „„X“ aktualisieren“ mit Warnhinweis | T |
| 27o | In einer App anmelden und speichern | Titel = App-Name, „Mit dieser App verknüpfen“; danach Ausfüllen ohne Rückfrage | H (echte Apps) |
| 27p | Mit Minta ausgefüllt und abgesendet | Keine Speichern-Frage | A |

## Phase 5b – Stick-Pflege

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 27a | Startseite ohne je gemachtes Backup | Hinweis „Noch kein Backup – jetzt abgleichen?“ | A |
| 27b | Hinweis antippen → Stick-Pflege | Speicherplatz mit echter Stick-Grösse, „Davon Minta“ nach Prüfung | T |
| 27c | „Prüfung starten“ | Fortschritt, dann „Alles in Ordnung …“; Dauer bei vielen Scans notieren | T |
| 27d | Stick während der Prüfung abziehen | Sofort gesperrt | T |

## Phase 5c – Import

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 27e | Im bisherigen Manager CSV exportieren (lokal, nicht in der Cloud) | Datei im Download-Ordner | H |
| 27f | Sicherheit → „CSV importieren“ → Datei wählen | Minta sperrt nicht; „Erkannt: …“ mit Anzahl Logins/2FA/Notizen | T |
| 27g | „… Einträge verschlüsselt speichern“ | „… importiert“; Einträge in Passwörter, 2FA-Codes laufen | A |
| 27h | „CSV-Datei jetzt löschen“ | „gelöscht“ – in der Dateien-App prüfen, dass sie weg ist | T |
| 27i | Dieselbe CSV nochmals importieren | Alles „Schon vorhanden (übersprungen)“ | A |
| 27j | Stichproben: Sonderzeichen/Umlaute im Passwort, Login mit 2FA | Stimmen exakt | H |

## Phase 5d – Neue Oberfläche (0.12.0)

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 27q | Untere Leiste: Tresor, Suche, 2FA, Sicherheit antippen | Reiter wechselt, Zurück führt zum Tresor | A |
| 27r | Mint-Knopf in der Mitte | Scanner öffnet sich für ein neues Dokument | A |
| 27s | Dunkelmodus und grosse Schrift einschalten | Alles lesbar, nichts abgeschnitten | H |
| 27t | Schwaches Passwort speichern → Hinweis auf der Startseite → „Neues Passwort generieren“ | Neues Passwort gilt erst nach „Speichern“ | A |
| 27u | Neuer Stick: „Passphrase vorschlagen“ | 6 Wörter ganz sichtbar, müssen wiederholt werden | H |

## Phase 6 – Sicherheitsnetz (am Schluss, ändert das Passwort)

| # | Schritt | Erwartet | Emu |
|---|---------|----------|-----|
| 28 | Jetzt abgleichen → Stick wechseln → freigeben | „Backup-Stick ist aktuell“ | T |
| 29 | Abgleich starten, 60 s warten | „Abgleich-Zeit abgelaufen“ | T |
| 30 | Nur Backup-Stick, entsperren | Alle Einträge, Seiten, Dateien da; Stick-Pflege zeigt „Letztes Backup heute“ | T |
| 30a | Haupt-Stick nach dem Abgleich wieder anstecken (ohne zu sperren) | Backup-Hinweis auf der Startseite verschwindet | T |
| 31 | Passwort ändern, sperren, neu entsperren | Funktioniert | A |
| 32 | Notfall-Wörter → neues Passwort | Tresor offen | A |
| 33 | Erneut abgleichen, Backup-Stick prüfen | Neues Passwort gilt dort | T |

## Was der Emulator nicht ersetzt

- Echte USB-OTG-Erkennung, Abziehen im laufenden Betrieb, langsame Sticks
- Kamera-Qualität und Kantenerkennung auf echtem Papier
- Entsperr-Zeit (Argon2id) auf dem echten Handy
- Verhalten echter Apps beim Autofill

## Automatisierung (umgesetzt)

Zwei GitHub-Workflows (Repo ist öffentlich, daher kostenlose Runner):

- **Prüfen** (`.github/workflows/check.yml`): bei jedem Push `flutter analyze`, alle Dart-Tests,
  Release-APK, Kontrolle „nur Kamera-Berechtigung“.
- **Emulator-Tests** (`.github/workflows/emulator.yml`): Android 14 (x86_64, KVM) mit der echten
  App. Python + uiautomator2 (`ci/emulator/minta_e2e.py`) bedient sie wie ein Mensch, auch die
  Android-Dialoge (Ordner-Freigabe, Dateiauswahl, Kamera-Erlaubnis, Autofill).
  - Stick-Ersatz: virtuelle Disk und SD-Karte des Emulators als Wechseldatenträger; Ein- und
    Ausstecken mit `sm mount/unmount`.
  - Kamera-Ersatz: Emulator-„Virtual Scene“ mit QR-Poster; Texterkennung deterministisch über
    „Foto importieren“ mit einem Test-Brief (`ci/emulator/fixtures`).
  - Autofill: kleine Test-Login-App (`ci/loginapp`) – Speichern und Ausfüllen.
  - Test-Build mit `MINTA_CI=1`: ohne FLAG_SECURE (für Bildschirmfotos bei Fehlern), Version
    endet auf „-ci“. Nie an Nutzer weitergeben.
  - Ergebnis: Tabelle in der Zusammenfassung des Laufs, Annotationen, Artefakte `e2e-out-app` und
    `e2e-out-backup`, Branch `ci-results` (Ordner `app/` und `backup/`: Bericht, Log, Fotos, UI-Bäume).
  - Die Tests laufen in zwei frischen Emulatoren (Backup/Passwort getrennt vom Rest), weil sich der
    Emulator im langen Dauerlauf gelegentlich ohne Meldung beendete. Ursache ungeklärt.
  - Tests mit ⚠️ („unsicher“) hängen von der virtuellen Kamera ab und lassen den Lauf nicht
    scheitern.
  - Die Kamera läuft mit dem Emulator-Makro `Walk_to_image_room` zum QR-Poster.
  - Jeder unbehandelte Fehler der App lässt den laufenden Test scheitern.
  - Gefundene echte Fehler: Speichern-Dialog von Autofill wurde ab Android 14 blockiert; Bytes aus
    der Dateiauswahl waren schreibgeschützt (CSV-Import, Foto-Import, Anhänge scheiterten);
    Autofill-Leiste fehlte für TalkBack; QR-Scanner erkannte bis 0.11.1 nie einen Code; Kamera
    startete nach schnellem Zu und Auf nicht.

Abgedeckt: Phase 1–2, 3 (Ablauf), 3b, 5, 5b, 5c, 6 (ausser Schritt 33). Weiterhin nur von Hand:
alles mit **H** in der Tabelle.
