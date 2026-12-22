#!/usr/bin/env bash
# Läuft im gestarteten Emulator (siehe .github/workflows/emulator.yml):
# Sticks vorbereiten, APKs installieren, Testskript starten.
set -u
OUT="${MINTA_OUT:-$PWD/e2e-out}"
mkdir -p "$OUT"
log() { echo "[run.sh] $*" | tee -a "$OUT/log.txt"; }

adb root >/dev/null 2>&1 || true
sleep 3
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = "1" ]; do sleep 2; done
# Absturz-/„reagiert nicht“-Dialoge des langsamen Emulators ausblenden.
adb shell settings put global hide_error_dialogs 1
adb shell settings put global anr_show_background 0

# Logcat mitschreiben (hilft bei Abstürzen).
adb logcat -c || true
adb logcat -v time > "$OUT/logcat.txt" 2>&1 &
LOGCAT=$!

# Zwei Wechseldatenträger als USB-Stick-Ersatz: virtuelle Disk + SD-Karte des Emulators.
adb shell sm set-virtual-disk true
sleep 8
log "Disks vor dem Formatieren:"; adb shell sm list-disks | tee -a "$OUT/log.txt"
for disk in $(adb shell sm list-disks | tr -d '\r'); do
  log "Formatiere $disk als Wechseldatenträger"
  adb shell sm partition "$disk" public || true
done
sleep 8
log "Volumes:"; adb shell sm list-volumes all | tee -a "$OUT/log.txt"
# CI-Build: Stick-Wurzel ist der Ordner minta-stick (oberste Ebene einer SD-Karte
# lässt Android nicht freigeben).
for uuid in $(adb shell sm list-volumes public | tr -d '\r' | awk '$2=="mounted"{print $3}'); do
  adb shell mkdir -p "/storage/$uuid/minta-stick" && log "Ordner minta-stick auf $uuid"
done

# Animationen aus (Flutter folgt der Einstellung „Übergangsanimationen“).
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell settings put system screen_off_timeout 1800000
adb shell svc power stayon true

# System sich beruhigen lassen (Launcher, Play-Dienste starten nach dem Booten).
sleep 45
adb install -r "$MINTA_APK" | tee -a "$OUT/log.txt"
adb install -r "$LOGIN_APK" | tee -a "$OUT/log.txt"

python3 "$(dirname "$0")/minta_e2e.py"
STATUS=$?

log "Emulator-Prozess und Gerät am Ende:"
{ ps -eo pid,stat,etime,rss,comm | grep -i qemu; adb devices; } | tee -a "$OUT/log.txt"
sudo dmesg 2>/dev/null | grep -iE "oom|killed process|segfault|qemu" | tail -10 | tee -a "$OUT/log.txt"
kill "$LOGCAT" 2>/dev/null || true
log "Testskript beendet mit $STATUS"
echo "$STATUS" > "$OUT/exit-code"
exit "$STATUS"
