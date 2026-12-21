| Test | Ergebnis | Dauer | Fehler |
|---|---|---|---|
| 01 Stick erkannt und freigegeben | ✅ ok | 18.3 s |  |
| 02 Tresor einrichten mit 24 Notfall-Wörtern | ✅ ok | 62.4 s |  |
| 03 Nur Kamera-Berechtigung | ✅ ok | 0.1 s |  |
| 04 Verlassen sperrt, Entsperren klappt | ✅ ok | 23.3 s |  |
| 05 Login anlegen und finden | ✅ ok | 19.3 s |  |
| 06 2FA-Code per Schlüssel | ❌ fehler | 13.6 s | Fail: Kein laufender 6-stelliger Code sichtbar |
| 07 Karte: Prüfziffer, Kartenart, verdeckte Nummer | ✅ ok | 37.1 s |  |
| 08 Suche findet Inhaber, nie Kartennummern | ✅ ok | 13.8 s |  |
| 09 CSV-Import mit Löschen der Datei | ❌ fehler | 34.7 s | Fail: „Erkannt: Bitwarden“ nicht gesehen (nach 20 s) |
| 10 Dokument aus Foto, Texterkennung, Suche | ❌ fehler | 40.7 s | Fail: „Zuschneiden“ nicht gesehen (nach 20 s) |
| 11 Kamera: Erlaubnis und Seite scannen | ✅ ok | 60.5 s |  |
| 12 2FA per QR-Code (Virtual Scene) | ⚠️ unsicher | 42.3 s | Fail: QR-Code auf dem Poster nicht erkannt (Kamera blickt evtl. nicht auf die Wand) |
| 13 Autofill einschalten | ✅ ok | 25.2 s |  |
| 14 Autofill: neuen Login in Minta speichern | ❌ fehler | 31.9 s | Fail: „Speichern für“ nicht gesehen (nach 20 s) |
| 15 Autofill: mit Minta ausfüllen | ❌ fehler | 47.6 s | Fail: „Passend“ nicht gesehen (nach 20 s) |
| 16 Stick abziehen sperrt sofort | ✅ ok | 46.1 s |  |
| 17 Stick-Pflege: Prüfung | ✅ ok | 4.5 s |  |
| 18 Backup abgleichen und Backup-Stick öffnen | ❌ fehler | 57.4 s | Fail: „CI Brief“ nicht gesehen (nach 10 s) |
| 19 Abgleich-Zeitfenster läuft nach 60 s ab | ✅ ok | 85.3 s |  |
| 20 Master-Passwort ändern | ✅ ok | 65.6 s |  |
| 21 Notfall-Wörter: neues Passwort setzen | ✅ ok | 43.9 s |  |
