#!/usr/bin/env python3
"""Emulator-Tests für Minta – bedient die echte App wie ein Mensch.

Stick-Ersatz: zwei Wechseldatenträger des Emulators (virtuelle Disk und SD-Karte),
ein- und ausgesteckt mit `sm mount/unmount`. Kamera-Ersatz: Emulator-„Virtual Scene“.
Autofill: kleine Test-Login-App (ci/loginapp).

Nur Testdaten. Ergebnisse, Bildschirmfotos und UI-Bäume landen in $MINTA_OUT.
"""

import glob
import json
import os
import re
import subprocess
import sys
import time
import traceback

import uiautomator2 as u2

PKG = 'dev.minta.minta'
LOGIN_PKG = 'dev.minta.testlogin'
OUT = os.path.abspath(os.environ.get('MINTA_OUT', 'e2e-out'))
ARGON = 180  # Sekunden: Argon2id mit 256 MiB im Emulator
PW1 = 'Mint-Test-2026!kurz'
PW2 = 'Neu-Test-2026!wechsel'
PW3 = 'Notfall-Test-2026!neu'
AUTOFILL_USER = 'ci-user@minta.test'
AUTOFILL_PW = 'Autofill#Test-77'

d = None
state = {'pw': PW1, 'words': [], 'stick_a': None, 'stick_b': None}
results = []


class Fail(Exception):
    pass


# ---------------------------------------------------------------- adb / Sticks

def adb(cmd, timeout=120):
    r = subprocess.run(['adb', 'shell', cmd], capture_output=True, text=True, timeout=timeout)
    return (r.stdout + r.stderr).strip()


def log(msg):
    line = f'[{time.strftime("%H:%M:%S")}] {msg}'
    print(line, flush=True)
    with open(os.path.join(OUT, 'log.txt'), 'a') as f:
        f.write(line + '\n')


def volumes():
    vols = []
    for line in adb('sm list-volumes public').splitlines():
        p = line.split()
        if len(p) >= 3 and p[0].startswith('public:'):
            vols.append({'id': p[0], 'state': p[1], 'uuid': p[2]})
    return sorted(vols, key=lambda v: v['id'])


def stick(which, mounted):
    vid = state[which]
    adb(f'sm {"mount" if mounted else "unmount"} {vid}')
    want = 'mounted' if mounted else 'unmounted'
    for _ in range(30):
        v = next((v for v in volumes() if v['id'] == vid), None)
        if v and v['state'] == want:
            log(f'Stick {which} ({vid}) → {want}')
            return
        time.sleep(0.5)
    log(f'WARNUNG: Stick {which} ({vid}) nicht {want}: {volumes()}')


def host_memory():
    """Speicher des Runners und des Emulators – hilft, wenn der Emulator wegbricht."""
    try:
        with open('/proc/meminfo') as f:
            free = int(re.search(r'MemAvailable:\s+(\d+)', f.read()).group(1)) // 1024
        rss = subprocess.run("ps -eo rss,comm | awk '/qemu/{s+=$1} END{print int(s/1024)}'",
                             shell=True, capture_output=True, text=True, timeout=10).stdout.strip()
        return f'frei {free} MB, Emulator {rss} MB'
    except Exception as e:  # noqa: BLE001
        return f'Speicher unbekannt: {e}'


_seen_errors = 0


def app_errors():
    """Neue unbehandelte Fehler der App – auch solche, die man auf dem Bildschirm nicht sieht."""
    global _seen_errors
    lines = []
    try:
        with open(os.path.join(OUT, 'logcat.txt'), errors='replace') as f:
            for line in f:
                if 'Unhandled Exception' in line or 'FATAL EXCEPTION' in line:
                    lines.append(line.strip())
    except FileNotFoundError:
        return []
    new = lines[_seen_errors:]
    _seen_errors = len(lines)
    return [line.split('): ', 1)[-1][:250] for line in new]


# ---------------------------------------------------------------- UI-Helfer

def q(text):
    return text.replace('"', '')


def X(text, exact=False):
    t = q(text)
    if exact:
        return f'//*[@text="{t}" or @content-desc="{t}"]'
    # Flutter legt Texte über einem Eingabefeld oft in dessen hint.
    return f'//*[contains(@text,"{t}") or contains(@content-desc,"{t}") or contains(@hint,"{t}")]'


def XI(text):
    """Ohne Gross-/Kleinschreibung (für System-Dialoge)."""
    t = q(text).lower()
    up = 'ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ'
    lo = 'abcdefghijklmnopqrstuvwxyzäöü'
    return (f'//*[contains(translate(@text,"{up}","{lo}"),"{t}") or '
            f'contains(translate(@content-desc,"{up}","{lo}"),"{t}")]')


SYSTEM_NAGS = [
    ("isn't responding", ['wait', 'warten']),
    ('reagiert nicht', ['warten', 'wait']),
    ('keeps stopping', ['close app', 'app schließen']),
]


def dismiss_nags():
    """Langsamer Emulator: System-Dialoge („… reagiert nicht“) wegklicken."""
    for text, buttons in SYSTEM_NAGS:
        if d.xpath(XI(text)).all():
            log(f'System-Dialog „{text}“ – klicke weg')
            for b in buttons:
                els = d.xpath(XI(b)).all()
                if els:
                    els[0].click()
                    time.sleep(1)
                    break


def find(text, timeout=10, exact=False, ci=False):
    sel = d.xpath(XI(text) if ci else X(text, exact))
    end = time.time() + timeout
    while True:
        if sel.wait(timeout=min(3, max(0.1, end - time.time()))):
            els = sel.all()
            if els:
                return els[0]
        dismiss_nags()
        if time.time() >= end:
            return None


def see(text, timeout=10, exact=False, ci=False):
    el = find(text, timeout, exact, ci)
    if el is None:
        raise Fail(f'„{text}“ nicht gesehen (nach {timeout} s)')
    return el


def gone(text, timeout=10):
    return d.xpath(X(text)).wait_gone(timeout=timeout)


def tap(text, timeout=10, exact=False, ci=False, last=False):
    end = time.time() + timeout
    while True:
        dismiss_nags()
        els = d.xpath(XI(text) if ci else X(text, exact)).all()
        if els:
            (els[-1] if last else els[0]).click()
            time.sleep(0.6)
            return
        if time.time() >= end:
            raise Fail(f'„{text}“ zum Antippen nicht gesehen (nach {timeout} s)')
        time.sleep(0.5)


def tap_any(texts, timeout=10, ci=True):
    end = time.time() + timeout
    while time.time() < end:
        dismiss_nags()
        for t in texts:
            els = d.xpath(XI(t) if ci else X(t)).all()
            if els:
                els[0].click()
                time.sleep(0.8)
                return t
        time.sleep(0.5)
    raise Fail(f'Keiner von {texts} gesehen')


def tap_button(labels, timeout=15):
    """Knopf in einem System-Dialog: genauer Text, ohne Gross-/Kleinschreibung."""
    up = 'ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ'
    lo = 'abcdefghijklmnopqrstuvwxyzäöü'
    end = time.time() + timeout
    while time.time() < end:
        dismiss_nags()
        for label in labels:
            t = q(label).lower()
            els = d.xpath(f'//android.widget.Button[translate(@text,"{up}","{lo}")="{t}"]').all()
            if els:
                els[0].click()
                time.sleep(1)
                return label
        time.sleep(0.5)
    raise Fail(f'Knopf {labels} nicht gesehen')


def edits():
    return d.xpath('//android.widget.EditText').all()


def fill(index, value, label=''):
    """Schreibt in das n-te Eingabefeld (Reihenfolge auf dem Bildschirm)."""
    for _ in range(10):
        if len(edits()) > index:
            break
        time.sleep(0.5)
    fields = edits()
    if len(fields) <= index:
        raise Fail(f'Eingabefeld {index} ({label}) fehlt – nur {len(fields)} da')
    fields[index].click()
    time.sleep(0.3)
    obj = d(className='android.widget.EditText', instance=index)
    obj.set_text(value)
    time.sleep(0.3)


def first(xpath, timeout=5):
    sel = d.xpath(xpath)
    if sel.wait(timeout=timeout):
        els = sel.all()
        if els:
            return els[0]
    return None


def fill_id(identifier, value):
    el = first(f'//*[@resource-id="{identifier}"]//android.widget.EditText', 5)
    if el is None:
        el = first(f'//*[@resource-id="{identifier}"]', 2)
    if el is None:
        return False
    el.click()
    time.sleep(0.3)
    d(focused=True).set_text(value)
    time.sleep(0.3)
    return True


def texts():
    out = []
    for el in d.xpath('//*').all():
        for k in ('text', 'content-desc', 'hint'):
            v = el.attrib.get(k)
            if v:
                out.append(v)
    return out


def snap(name):
    base = os.path.join(OUT, name)
    try:
        d.screenshot(base + '.png')
    except Exception as e:  # noqa: BLE001
        log(f'Screenshot fehlgeschlagen: {e}')
    try:
        with open(base + '.xml', 'w') as f:
            f.write(d.dump_hierarchy())
    except Exception as e:  # noqa: BLE001
        log(f'UI-Baum fehlgeschlagen: {e}')


# ---------------------------------------------------------------- Minta-Abläufe

def on_home():
    return bool(d.xpath(X('Sperren', exact=True)).all()) and bool(d.xpath(X('Neu', exact=True)).all())


def start_minta():
    if d.app_current().get('package') != PKG:
        d.app_start(PKG)
        time.sleep(2)


def grant_stick():
    """Android-Ordnerauswahl: Stick-Wurzel freigeben."""
    tap('Stick auswählen')
    pick_stick_root()


def pick_stick_root():
    """Im CI-Build ist die Stick-Wurzel der Ordner minta-stick (siehe StickPlugin.kt)."""
    tap('minta-stick', 20, exact=True)
    time.sleep(1)
    tap_button(['use this folder', 'diesen ordner verwenden'], timeout=20)
    tap_button(['allow', 'zulassen'], timeout=15)
    gone('Allow Minta', 10)


def unlock(pw=None, timeout=ARGON):
    pw = pw or state['pw']
    see('Stick erkannt', 30)
    fill(0, pw, 'Master-Passwort')
    started = time.time()
    tap('Entsperren', exact=True)
    end = time.time() + timeout
    clear = 0
    while time.time() < end:
        # Zweimal hintereinander weder Passwort-Maske noch Fortschritt = offen.
        busy = d.xpath(X('Stick erkannt')).all() or d.xpath(X('Tresor wird entschlüsselt')).all()
        clear = 0 if busy else clear + 1
        if clear >= 2:
            log(f'Entsperrt in {time.time() - started:.1f} s')
            time.sleep(1)
            return
        if busy and find('Passwort stimmt nicht', 0.5):
            snap('entsperren-falsch')
            raise Fail('Passwort abgelehnt')
        time.sleep(1)
    raise Fail('Entsperren dauerte zu lange')


def home():
    """Minta entsperrt auf der Startseite – egal, wo wir gerade sind."""
    start_minta()
    for _ in range(8):
        if on_home():
            return
        if find('Stick freigeben', 1):
            grant_stick()
            continue
        if find('Stick erkannt', 1):
            unlock()
            continue
        d.press('back')
        time.sleep(1)
        start_minta()
    if not on_home():
        raise Fail('Startseite nicht erreichbar')


def lock():
    home()
    tap('Sperren', exact=True)
    see('Stick erkannt', 15)


def new_entry(label):
    home()
    tap('Neu', exact=True)
    see('Neu hinzufügen', 10)
    tap(label, exact=True)


def scroll_to(text, exact=False, last=False, tries=8):
    """Element suchen und so weit scrollen, dass es über der unteren Leiste liegt."""
    height = d.window_size()[1]
    for _ in range(tries):
        els = d.xpath(X(text, exact)).all()
        if els:
            el = els[-1] if last else els[0]
            if 0.12 * height < el.center()[1] < 0.82 * height:
                return el
        d.swipe_ext('up', scale=0.4)
        time.sleep(0.8)
    raise Fail(f'„{text}“ auch nach Scrollen nicht gesehen')


def tap_scroll(text, exact=False, last=False):
    scroll_to(text, exact, last).click()
    time.sleep(0.6)


def security(item=None):
    """Reiter Sicherheit von oben, dann ein Punkt darin."""
    home()
    tap('Sicherheit', exact=True)
    for _ in range(2):  # der Reiter merkt sich, wohin gescrollt wurde
        d.swipe_ext('down', scale=0.7)
        time.sleep(0.4)
    if item:
        tap_scroll(item, exact=True)


def search(term):
    home()
    tap('Suche', exact=True)
    fill(0, term, 'Suche')
    time.sleep(1.5)


def save_form():
    tap('Speichern', exact=True)
    time.sleep(2)


def pick_document(name):
    """Datei in der Android-Dateiauswahl öffnen.

    Nur auf den Dateinamen tippen: Das Vorschau-Symbol trägt den Namen auch
    („Preview the file …“) und öffnet sonst einen Betrachter statt der Auswahl.
    """
    title = d(resourceId='android:id/title', text=name)
    if title.wait(timeout=5):
        title.click()
        return
    for t in ['Show roots', 'Stammverzeichnisse anzeigen', 'Menü öffnen']:
        if d.xpath(XI(t)).all():
            d.xpath(XI(t)).all()[0].click()
            time.sleep(1)
            break
    tap_any(['downloads'], timeout=10)
    if not title.wait(timeout=15):
        raise Fail(f'Datei „{name}“ nicht in der Auswahl')
    title.click()


def push_file(local, remote):
    subprocess.run(['adb', 'push', local, remote], check=True, capture_output=True)
    adb(f'am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://{remote}')
    time.sleep(1)


FIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'fixtures')

# ---------------------------------------------------------------- Tests

TESTS = []


def test(name, soft=False, gate=False):
    def deco(fn):
        TESTS.append((name, fn, soft, gate))
        return fn
    return deco


@test('01 Stick erkannt und freigegeben', gate=True)
def t_stick():
    d.app_start(PKG, stop=True)
    see('Stick freigeben', 40)
    snap('01-freigeben')
    grant_stick()
    see('Einrichten', 30)


@test('02 Tresor einrichten mit 24 Notfall-Wörtern', gate=True)
def t_setup():
    tap('Einrichten', exact=True)
    fill(0, PW1, 'Master-Passwort')
    fill(1, PW1, 'Wiederholen')
    tap('Weiter', exact=True)
    tap('Wörter anzeigen', ARGON)
    time.sleep(1)
    snap('02-woerter')
    found = {}
    for _ in range(6):
        for el in d.xpath('//*[starts-with(@resource-id,"recovery-word-")]').all():
            n = int(el.attrib['resource-id'].rsplit('-', 1)[1])
            w = (el.attrib.get('text') or el.attrib.get('content-desc') or '').strip()
            if w:
                found[n] = w
        if len(found) >= 24:
            break
        d.swipe_ext('up', scale=0.5)
        time.sleep(1)
    words = [found.get(i, '') for i in range(1, 25)]
    if not all(re.fullmatch(r'[a-z]{3,8}', w) for w in words):
        log(f'Wörter über IDs unvollständig ({words}) – lese Texte')
        words = [t for t in texts() if re.fullmatch(r'[a-z]{3,8}', t)]
    if len(words) != 24:
        raise Fail(f'{len(words)} statt 24 Wörter gelesen')
    state['words'] = words
    with open(os.path.join(OUT, 'notfall-woerter-test.txt'), 'w') as f:
        f.write(' '.join(words) + '\n')
    tap('Alle 24 abgeschrieben')
    see('Kurz prüfen', 10)
    snap('02-pruefen')
    asked = []
    for el in d.xpath('//*[starts-with(@resource-id,"recovery-check-")]').all():
        asked.append(int(el.attrib['resource-id'].rsplit('-', 1)[1]))
    if len(asked) != 3:
        joined = ' '.join(texts())
        asked = [int(n) for n in re.findall(r'Wort (\d+)', joined)][:3]
    if len(asked) != 3:
        raise Fail(f'Abgefragte Positionen nicht gefunden: {asked}')
    for i, pos in enumerate(asked):
        if not fill_id(f'recovery-check-{pos}', words[pos - 1]):
            fill(i, words[pos - 1], f'Wort {pos}')
    tap('Prüfen und speichern')
    see('Dein Tresor ist bereit', ARGON)
    tap('Tresor öffnen', exact=True)
    time.sleep(2)
    if not on_home():
        raise Fail('Nach dem Einrichten nicht auf der Startseite')


@test('03 Nur Kamera-Berechtigung')
def t_permissions():
    dump = adb(f'dumpsys package {PKG}')
    m = re.search(r'requested permissions:\n((?:\s+\S+\n)+)', dump)
    perms = set(re.findall(r'[\w.]+', m.group(1))) if m else set()
    log(f'Berechtigungen: {sorted(perms)}')
    allowed = {'android.permission.CAMERA', f'{PKG}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'}
    if not perms:
        raise Fail('Berechtigungsliste nicht gefunden')
    if perms - allowed:
        raise Fail(f'Unerwartete Berechtigungen: {sorted(perms - allowed)}')


@test('04 Verlassen sperrt, Entsperren klappt')
def t_leave_locks():
    home()
    d.press('home')
    time.sleep(2)
    d.app_start(PKG)
    see('Stick erkannt', 15)
    unlock()


@test('05 Login anlegen und finden')
def t_login():
    new_entry('Passwort')
    see('Speichern', 10, exact=True)
    snap('05-formular')
    fill(0, 'CI Testbank', 'Titel')
    fill(1, 'anna@testbank.ch', 'Benutzer')
    fill(2, 'Bank-Passwort!1', 'Passwort')
    fill(3, 'https://ebanking.testbank.ch', 'Webseite')
    save_form()
    search('Testbank')
    see('CI Testbank', 10)


@test('06 2FA-Code per Schlüssel')
def t_totp():
    new_entry('2FA-Code')
    snap('06-formular')
    tap('Schlüssel eingeben')
    fill(0, 'jbsw y3dp ehpk 3pxp', 'Schlüssel')
    tap('Übernehmen', exact=True)
    time.sleep(1)
    fill(0, 'CI 2FA', 'Titel')
    save_form()
    # Der Code steckt bei Flutter oft in einem Sammel-Knoten
    # ('2FA-Code\n541 694\nNächster: …'), darum im ganzen Text suchen.
    found = [t for t in texts() if re.search(r'(^|\n)\d{3} ?\d{3}($|\n)', t)]
    if not found:
        snap('06-detail')
        raise Fail('Kein laufender 6-stelliger Code sichtbar')


@test('07 Karte: Prüfziffer, Kartenart, verdeckte Nummer')
def t_card():
    new_entry('Karte')
    snap('07-formular')
    fill(0, 'CI Visa', 'Titel')
    fill(1, 'Erika Muster', 'Inhaber')
    fill(2, '4111111111111112', 'Nummer falsch')
    see('Prüfziffer', 5)
    fill(2, '4111111111111111', 'Nummer')
    see('Visa', 5)
    fill(3, '1230', 'Ablauf')
    save_form()
    see('1111', 10)
    snap('07-detail')


@test('08 Suche findet Inhaber, nie Kartennummern')
def t_search():
    search('Erika')
    see('CI Visa', 10)
    search('411111')
    if find('CI Visa', 3):
        raise Fail('Suche findet die Kartennummer')


@test('09 CSV-Import mit Löschen der Datei')
def t_import():
    push_file(os.path.join(FIX, 'minta-import.csv'), '/sdcard/Download/minta-import.csv')
    security('CSV importieren')
    tap('CSV-Datei auswählen')
    pick_document('minta-import.csv')
    see('Erkannt: Bitwarden', 20)
    snap('09-vorschau')
    tap('verschlüsselt speichern')
    see('importiert', 60)
    tap('CSV-Datei jetzt löschen')
    see('gelöscht', 10)
    if 'minta-import.csv' in adb('ls /sdcard/Download'):
        raise Fail('CSV-Datei liegt noch im Download-Ordner')
    tap('Fertig', exact=True)
    search('CI Shop')
    see('CI Shop', 10)
    # Nochmals importieren → alles schon vorhanden.
    push_file(os.path.join(FIX, 'minta-import.csv'), '/sdcard/Download/minta-import.csv')
    security('CSV importieren')
    tap('CSV-Datei auswählen')
    pick_document('minta-import.csv')
    see('Schon vorhanden', 20)
    d.press('back')


@test('10 Dokument aus Foto, Texterkennung, Suche')
def t_ocr():
    push_file(os.path.join(FIX, 'minta-brief.png'), '/sdcard/Download/minta-brief.png')
    adb(f'pm grant {PKG} android.permission.CAMERA')
    new_entry('Dokument')
    time.sleep(3)
    snap('10-scanner')
    if find('Seite aufnehmen', 5):
        d.press('back')  # Scanner ohne Seiten schliessen → Formular
        gone('Seite aufnehmen', 10)
        time.sleep(2)  # Übergang abwarten, sonst trifft der Tipp daneben
    snap('10-formular')
    tap('Foto importieren', 15)
    pick_document('minta-brief.png')
    see('Zuschneiden', 20)
    snap('10-zuschneiden')
    tap('Seite übernehmen', 15)
    time.sleep(1)
    gone('Text wird erkannt', 120)
    fill(0, 'CI Brief', 'Titel')
    save_form()
    see('Als PDF exportieren', 20)
    scroll_to('Text · Seite 1')
    snap('10-detail')
    search('Zitronenbaum')
    see('CI Brief', 10)


@test('13 Autofill einschalten')
def t_autofill_on():
    adb(f'settings put secure autofill_service {PKG}/.MintaAutofillService')
    time.sleep(1)
    security()
    scroll_to('Autofill ist aktiv')
    d.press('back')


def login_app():
    d.app_start(LOGIN_PKG, stop=True)
    see('Test-Login', 15)


@test('14 Autofill: neuen Login in Minta speichern')
def t_autofill_save():
    login_app()
    d(description='feld-benutzer').click()
    time.sleep(1.5)
    d(description='feld-benutzer').set_text(AUTOFILL_USER)
    d(description='feld-passwort').click()
    d(description='feld-passwort').set_text(AUTOFILL_PW)
    d.press('back')  # Tastatur zu
    tap('Anmelden', exact=True)
    time.sleep(2)
    snap('14-speichern-frage')
    tap_button(['save', 'speichern'], timeout=15)
    see('Speichern für', 20)
    unlock()
    see('Login speichern', 20)
    snap('14-login-speichern')
    tap('Verschlüsselt speichern')
    time.sleep(3)
    if d.app_current().get('package') == PKG and find('Login speichern', 1):
        raise Fail('Speichern-Dialog blieb offen')


@test('15 Autofill: mit Minta ausfüllen')
def t_autofill_fill():
    login_app()
    d(description='feld-benutzer').click()
    tap('Mit Minta ausfüllen', 15)
    see('Ausfüllen für', 20)
    unlock()
    see('Passend', 20)
    snap('15-auswahl')
    tap(AUTOFILL_USER)
    time.sleep(2)
    see('Test-Login', 10)
    tap('Anmelden', exact=True)
    see(f'Angemeldet: {AUTOFILL_USER} | {AUTOFILL_PW}', 10)
    if find('save', 3, ci=True) and find('Minta', 1):
        raise Fail('Android fragt nach dem Ausfüllen trotzdem nach Speichern')


@test('16 Stick abziehen sperrt sofort')
def t_unplug():
    home()
    stick('stick_a', False)
    see('USB-C-Stick anstecken', 10)
    if on_home():
        raise Fail('Noch entsperrt nach dem Abziehen')
    stick('stick_a', True)
    see('Stick erkannt', 30)
    unlock()


@test('17 Stick-Pflege: Prüfung')
def t_care():
    security('Stick-Pflege öffnen')
    see('frei von', 15)
    tap_scroll('Prüfung starten')
    see('Alles in Ordnung', 120)
    snap('17-pflege')
    d.press('back')


@test('18 Backup abgleichen und Backup-Stick öffnen')
def t_backup():
    security('Jetzt abgleichen')
    see('Backup abgleichen', 15)
    stick('stick_a', False)
    stick('stick_b', True)
    see('Stick auswählen', 20)
    tap('Stick auswählen')
    pick_stick_root()
    see('Backup-Stick ist aktuell', 300)
    snap('18-abgeglichen')
    tap('Fertig – sperren')
    see('Stick erkannt', 20)
    unlock()
    search('Testbank')
    see('CI Testbank', 10)
    search('Zitronenbaum')
    see('CI Brief', 10)
    lock()
    stick('stick_b', False)
    stick('stick_a', True)
    see('Stick erkannt', 30)


@test('19 Abgleich-Zeitfenster läuft nach 60 s ab')
def t_sync_timeout():
    security('Jetzt abgleichen')
    see('Backup abgleichen', 15)
    see('Abgleich-Zeit abgelaufen', 90)


@test('20 Master-Passwort ändern')
def t_change_pw():
    security('Passwort ändern')
    see('Aktuelles Passwort', 10)
    fill(0, state['pw'], 'aktuell')
    fill(1, PW2, 'neu')
    fill(2, PW2, 'wiederholen')
    tap_scroll('Passwort ändern', last=True)
    gone('Aktuelles Passwort', ARGON * 2)
    state['pw'] = PW2
    lock()
    unlock(PW2)


@test('21 Notfall-Wörter: neues Passwort setzen')
def t_recovery():
    if len(state['words']) != 24:
        raise Fail('Keine Notfall-Wörter aus Test 02')
    lock()
    tap('Notfall-Wörter verwenden')
    see('Mit Notfall-Wörtern öffnen', 10)
    fill(0, ' '.join(state['words']), 'Wörter')
    tap('Tresor öffnen', exact=True)
    see('Neues Master-Passwort', ARGON)
    fill(0, PW3, 'neu')
    fill(1, PW3, 'wiederholen')
    tap('Speichern und öffnen')
    end = time.time() + ARGON * 2
    while time.time() < end and not on_home():
        time.sleep(2)
    if not on_home():
        raise Fail('Nach Notfall-Wörtern nicht geöffnet')
    state['pw'] = PW3
    lock()
    unlock(PW3)


# Kamera zuletzt: Die virtuelle Kamera belastet den Emulator am stärksten.

@test('11 Kamera: Erlaubnis und Seite scannen', soft=True)
def t_camera():
    adb(f'pm revoke {PKG} android.permission.CAMERA')
    new_entry('Dokument')
    tap_button(['while using the app', 'während der app-nutzung'], timeout=15)
    see('Seite aufnehmen', 20)
    time.sleep(4)  # Virtual Scene braucht einen Moment
    snap('11-kamera')
    if find('Stick erkannt', 1):
        raise Fail('Erlaubnis-Dialog hat gesperrt')
    tap('Seite aufnehmen')
    see('Zuschneiden', 30)
    tap('Seite übernehmen', 15)
    tap('Fertig (1)', 15)
    fill(0, 'CI Kamera-Scan', 'Titel')
    save_form()
    see('CI Kamera-Scan', 15)


def walk_to_poster():
    """Virtuelle Kamera mit dem mitgelieferten Makro des Emulators vor das Wandbild führen."""
    root = os.environ.get('ANDROID_HOME') or os.environ.get('ANDROID_SDK_ROOT') or ''
    macros = sorted(glob.glob(os.path.join(root, 'emulator', 'resources', 'macros', '*')))
    log(f'Makros: {[os.path.basename(m) for m in macros]}')
    for m in macros:
        if 'image' in os.path.basename(m).lower():
            r = subprocess.run(['adb', 'emu', 'automation', 'play', m],
                               capture_output=True, text=True, timeout=60)
            log(f'Makro {os.path.basename(m)}: {(r.stdout + r.stderr).strip()}')
            for i in range(10):
                if d.xpath(X('Minta CI')).all():
                    return
                snap(f'12-weg-{i}')
                time.sleep(2)
            return


@test('12 2FA per QR-Code (Virtual Scene)', soft=True)
def t_qr():
    new_entry('2FA-Code')
    tap('QR-Code scannen')
    time.sleep(6)
    walk_to_poster()
    snap('12-qr')
    if not find('Minta CI', 20):
        d.press('back')
        raise Fail('QR-Code auf dem Poster nicht erkannt (Kamera blickt evtl. nicht auf die Wand)')
    save_form()


@test('22 Leiste: Reiter, Zurück und Scan-Knopf')
def t_nav():
    home()
    tap('2FA', exact=True)
    see('CI 2FA', 10)
    snap('22-2fa')
    d.press('back')
    time.sleep(1)
    if not on_home():
        raise Fail('Zurück im Reiter 2FA führt nicht zum Tresor')
    tap('Passwörter')
    see('CI Testbank', 10)
    tap('CI Testbank')
    see('Bearbeiten', 10)
    see('Sicherheit', 5, exact=True)
    snap('22-detail')
    d.press('back')
    time.sleep(1)
    d.press('back')
    time.sleep(1)
    if not on_home():
        raise Fail('Zurück aus Detail und Liste führt nicht zum Tresor')
    snap('22-start')
    tap('Scannen', exact=True)
    see('Seite aufnehmen', 20)
    d.press('back')
    time.sleep(1)
    see('Speichern', 10, exact=True)
    time.sleep(1.5)
    # Sofort zu, wieder auf: Die Kamera muss trotzdem starten.
    tap('Scannen', exact=True)
    see('Seite aufnehmen', 20)
    d.press('back')
    gone('Seite aufnehmen', 10)
    tap('Scannen', 10, exact=True)
    see('Seite aufnehmen', 20)
    time.sleep(8)
    snap('22-scanner')
    if find('Kamera konnte nicht', 1) or find('Kamera ist nicht', 1):
        raise Fail('Kamera startet nach schnellem Zu und Auf nicht')
    d.press('back')
    time.sleep(1)
    d.press('back')


# ---------------------------------------------------------------- Runner

def main():
    global d
    os.makedirs(OUT, exist_ok=True)
    d = u2.connect()
    try:
        d.settings['wait_timeout'] = 2
    except Exception:  # noqa: BLE001
        pass
    log(f'Gerät: {d.info}')
    vols = volumes()
    log(f'Wechseldatenträger: {vols}')
    if len(vols) < 2:
        log('WARNUNG: weniger als zwei Sticks – Backup-Test wird scheitern')
    state['stick_a'] = vols[0]['id'] if vols else None
    state['stick_b'] = vols[1]['id'] if len(vols) > 1 else None
    if state['stick_b']:
        stick('stick_b', False)

    only = os.environ.get('MINTA_ONLY')
    stop = False
    for name, fn, soft, gate in TESTS:
        if stop:
            results.append({'test': name, 'status': 'übersprungen', 'sekunden': 0, 'fehler': ''})
            continue
        if only and not any(name.startswith(o.strip()) for o in only.split(',')):
            continue
        log(f'▶ {name}  [{host_memory()}]')
        started = time.time()
        try:
            app_errors()  # Altes verwerfen
            fn()
            errors = app_errors()
            if errors:
                raise Fail('Fehler in der App: ' + errors[0])
            status = 'ok'
            err = ''
        except Exception as e:  # noqa: BLE001
            status = 'unsicher' if soft else 'fehler'
            err = f'{type(e).__name__}: {e}'
            log(traceback.format_exc())
            snap('FEHLER-' + name.split()[0])
        secs = time.time() - started
        results.append({'test': name, 'status': status, 'sekunden': round(secs, 1), 'fehler': err})
        log(f'  → {status} ({secs:.0f} s) {err}')
        if status != 'ok' and gate:
            stop = True
            log('Grundlage fehlt – restliche Tests übersprungen')
        if status != 'ok':
            # Für den nächsten Test aufräumen.
            for _ in range(4):
                d.press('back')
            for which in ('stick_a',):
                if state[which]:
                    stick(which, True)

    with open(os.path.join(OUT, 'results.json'), 'w') as f:
        json.dump(results, f, ensure_ascii=False, indent=2)
    lines = ['| Test | Ergebnis | Dauer | Fehler |', '|---|---|---|---|']
    icon = {'ok': '✅', 'fehler': '❌', 'unsicher': '⚠️', 'übersprungen': '⏭️'}
    for r in results:
        lines.append(f"| {r['test']} | {icon[r['status']]} {r['status']} | {r['sekunden']} s | {r['fehler'][:160]} |")
    summary = '\n'.join(lines)
    with open(os.path.join(OUT, 'summary.md'), 'w') as f:
        f.write(summary + '\n')
    print(summary)
    hard_fail = [r for r in results if r['status'] == 'fehler']
    for r in results:
        if r['status'] in ('fehler', 'unsicher'):
            level = 'error' if r['status'] == 'fehler' else 'warning'
            print(f"::{level} title={r['test']}::{r['fehler'][:300]}")
    return 1 if hard_fail else 0


if __name__ == '__main__':
    sys.exit(main())
