#!/usr/bin/env bash
# Führt einen Befehl aus; schlägt er fehl, erscheinen die letzten Zeilen als
# Annotation am Lauf (auch ohne Anmeldung lesbar).
TITLE="$1"; shift
LOG=$(mktemp)
"$@" 2>&1 | tee "$LOG"
STATUS=${PIPESTATUS[0]}
if [ "$STATUS" -ne 0 ]; then
  MSG=$(grep -v "^\s*$" "$LOG" | grep -iE "error|failed|exception|what went wrong|could not|>" | tail -n 25)
  [ -z "$MSG" ] && MSG=$(tail -n 25 "$LOG")
  MSG=$(printf '%s' "$MSG" | sed 's/%/%25/g' | awk 'BEGIN{ORS="%0A"} {print}')
  echo "::error title=${TITLE}::${MSG}"
fi
exit "$STATUS"
