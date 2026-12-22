| Test | Ergebnis | Dauer | Fehler |
|---|---|---|---|
| 01 Stick erkannt und freigegeben | ✅ ok | 16.6 s |  |
| 02 Tresor einrichten mit 24 Notfall-Wörtern | ✅ ok | 53.4 s |  |
| 03 Nur Kamera-Berechtigung | ✅ ok | 0.1 s |  |
| 04 Verlassen sperrt, Entsperren klappt | ✅ ok | 22.0 s |  |
| 05 Login anlegen und finden | ✅ ok | 20.2 s |  |
| 06 2FA-Code per Schlüssel | ✅ ok | 21.0 s |  |
| 07 Karte: Prüfziffer, Kartenart, verdeckte Nummer | ✅ ok | 17.5 s |  |
| 08 Suche findet Inhaber, nie Kartennummern | ✅ ok | 25.1 s |  |
| 09 CSV-Import mit Löschen der Datei | ✅ ok | 63.5 s |  |
| 10 Dokument aus Foto, Texterkennung, Suche | ❌ fehler | 29.3 s | Fail: Keiner von ['downloads'] gesehen |
| 11 Kamera: Erlaubnis und Seite scannen | ✅ ok | 57.4 s |  |
| 12 2FA per QR-Code (Virtual Scene) | ⚠️ unsicher | 41.9 s | Fail: QR-Code auf dem Poster nicht erkannt (Kamera blickt evtl. nicht auf die Wand) |
| 22 Leiste: Reiter, Zurück und Scan-Knopf | ✅ ok | 34.3 s |  |
| 13 Autofill einschalten | ✅ ok | 6.3 s |  |
| 14 Autofill: neuen Login in Minta speichern | ✅ ok | 32.1 s |  |
| 15 Autofill: mit Minta ausfüllen | ✅ ok | 32.4 s |  |
| 16 Stick abziehen sperrt sofort | ✅ ok | 45.1 s |  |
| 17 Stick-Pflege: Prüfung | ✅ ok | 7.8 s |  |
| 18 Backup abgleichen und Backup-Stick öffnen | ❌ fehler | 68.5 s | Fail: „CI Brief“ nicht gesehen (nach 10 s) |
| 19 Abgleich-Zeitfenster läuft nach 60 s ab | ✅ ok | 85.9 s |  |
| 20 Master-Passwort ändern | ✅ ok | 78.4 s |  |
| 21 Notfall-Wörter: neues Passwort setzen | ✅ ok | 40.8 s |  |
