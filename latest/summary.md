| Test | Ergebnis | Dauer | Fehler |
|---|---|---|---|
| 01 Stick erkannt und freigegeben | ✅ ok | 17.0 s |  |
| 02 Tresor einrichten mit 24 Notfall-Wörtern | ✅ ok | 63.3 s |  |
| 03 Nur Kamera-Berechtigung | ✅ ok | 0.1 s |  |
| 04 Verlassen sperrt, Entsperren klappt | ✅ ok | 27.8 s |  |
| 05 Login anlegen und finden | ✅ ok | 19.9 s |  |
| 06 2FA-Code per Schlüssel | ✅ ok | 13.9 s |  |
| 07 Karte: Prüfziffer, Kartenart, verdeckte Nummer | ✅ ok | 18.8 s |  |
| 08 Suche findet Inhaber, nie Kartennummern | ✅ ok | 13.9 s |  |
| 09 CSV-Import mit Löschen der Datei | ❌ fehler | 34.9 s | Fail: „Erkannt: Bitwarden“ nicht gesehen (nach 20 s) |
| 10 Dokument aus Foto, Texterkennung, Suche | ❌ fehler | 61.5 s | Fail: „Zuschneiden“ nicht gesehen (nach 20 s) |
| 11 Kamera: Erlaubnis und Seite scannen | ✅ ok | 56.1 s |  |
| 12 2FA per QR-Code (Virtual Scene) | ⚠️ unsicher | 43.1 s | Fail: QR-Code auf dem Poster nicht erkannt (Kamera blickt evtl. nicht auf die Wand) |
| 13 Autofill einschalten | ✅ ok | 27.9 s |  |
| 14 Autofill: neuen Login in Minta speichern | ✅ ok | 35.4 s |  |
| 15 Autofill: mit Minta ausfüllen | ✅ ok | 33.9 s |  |
| 16 Stick abziehen sperrt sofort | ✅ ok | 44.7 s |  |
| 17 Stick-Pflege: Prüfung | ✅ ok | 4.4 s |  |
| 18 Backup abgleichen und Backup-Stick öffnen | ❌ fehler | 58.3 s | Fail: „CI Brief“ nicht gesehen (nach 10 s) |
| 19 Abgleich-Zeitfenster läuft nach 60 s ab | ✅ ok | 85.0 s |  |
| 20 Master-Passwort ändern | ✅ ok | 64.0 s |  |
| 21 Notfall-Wörter: neues Passwort setzen | ✅ ok | 43.3 s |  |
