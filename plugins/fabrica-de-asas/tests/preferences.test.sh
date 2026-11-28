#!/usr/bin/env bash
# Tests for scripts/preferences.sh (installing, updating and disabling rules).
#
# Copies the plugin into a temporary folder, so a test can change a rule there
# to play the part of a new plugin version, and points the script at a
# throwaway Claude folder and plugin data folder.
#
# Usage: bash tests/preferences.test.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

mkdir -p "$T/plugin"
cp -r "$HERE/../.claude-plugin" "$HERE/../rules" "$HERE/../scripts" "$T/plugin/"
unset CLAUDE_PLUGIN_ROOT
export CLAUDE_CONFIG_DIR="$T/home/.claude" CLAUDE_PLUGIN_DATA="$T/data"
mkdir -p "$CLAUDE_CONFIG_DIR"
RULES="$CLAUDE_CONFIG_DIR/rules/fabrica-de-asas"
SRC="$T/plugin/rules"
TOTAL="$(ls "$SRC"/*.md | wc -l | tr -d ' ')"

prefs() { bash "$T/plugin/scripts/preferences.sh" "$@" 2>&1; }

PASS=0; FAILED=0
check() { # description, then a command that must succeed
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok   $label"; PASS=$((PASS + 1))
  else echo "FAIL $label"; FAILED=$((FAILED + 1)); fi
}
has() { printf '%s' "$1" | grep -qF -- "$2"; }
lacks() { ! has "$1" "$2"; }
count() { ls "$RULES"/*.md 2>/dev/null | wc -l | tr -d ' '; }

echo "-- install"
out="$(prefs session-start)"
check "first session installs every rule"            [ "$(count)" = "$TOTAL" ]
check "first session says the rules were installed"  has "$out" "acabaram de ser instaladas"

echo "-- disable"
out="$(prefs disable 10 50)"
check "disable answers with the list"                has "$out" "disabled=10 50"
check "disabled rules leave the folder"              [ ! -e "$RULES/10-como-conversar.md" ]
check "the other rules stay"                         [ "$(count)" = "$((TOTAL - 2))" ]
st="$(prefs status)"
check "status lists the disabled rules"              has "$st" "disabled=10 50"
check "disabling is not a hand edit"                 has "$st" "edited_by_hand=no"
check "nothing changed yet"                          has "$st" "disabled_changed="$'\n'
check "rules shows 10 as off"                        has "$(prefs rules)" $'10\toff\t10-como-conversar.md'
check "rules shows 20 as on"                         has "$(prefs rules)" $'20\ton\t20-como-trabalhar.md'
check "disabling twice keeps one entry"              has "$(prefs disable 10)" "disabled=10 50"
check "rule 00 cannot be disabled"                   has "$(prefs disable 00)" "cannot be disabled"
check "unknown code is refused"                      has "$(prefs disable 99)" "No rule with code 99"
check "a code must be two digits"                    has "$(prefs disable abc)" "Invalid rule code"
check "refused codes change nothing"                 has "$(prefs status)" "disabled=10 50"

out="$(prefs session-start)"
check "session tells Claude which rules are off"     has "$out" "Regras desligadas pela pessoa"
check "no notice while the disabled rules are unchanged" lacks "$out" "systemMessage"
check "next session keeps them out"                  [ ! -e "$RULES/10-como-conversar.md" ]

echo "-- a new plugin version changes a disabled rule and an enabled one"
echo "- line from the new version" >> "$SRC/10-como-conversar.md"
echo "- line from the new version" >> "$SRC/20-como-trabalhar.md"
out="$(prefs session-start)"
check "the update reaches the enabled rule"          grep -qF "line from the new version" "$RULES/20-como-trabalhar.md"
check "the changed disabled rule stays out"          [ ! -e "$RULES/10-como-conversar.md" ]
check "Claude is told rule 10 changed"               has "$out" "mudou ou tirou a(s) regra(s) 10,"
check "the person sees a notice"                     has "$out" "mudou uma regra que você desligou (10)"
check "status reports the change"                    has "$(prefs status)" "disabled_changed=10"
check "diff shows what changed in rule 10"           has "$(prefs diff)" "+- line from the new version"
check "diff names the disabled rule"                 has "$(prefs diff)" "disabled rule 10"
check "after the update the folder is not a hand edit" has "$(prefs status)" "edited_by_hand=no"
prefs disabled-ack >/dev/null
check "after ack nothing is reported"                has "$(prefs status)" "disabled_changed="$'\n'
check "after ack the session has no notice"          lacks "$(prefs session-start)" "systemMessage"

echo "-- enable"
out="$(prefs enable 10)"
check "enable answers with the rest of the list"     has "$out" "disabled=50"
check "the rule is back, in the plugin's current text" grep -qF "line from the new version" "$RULES/10-como-conversar.md"
check "enabling is not a hand edit"                  has "$(prefs status)" "edited_by_hand=no"
prefs enable 50 >/dev/null
check "everything on again"                          [ "$(count)" = "$TOTAL" ]
check "empty list after enabling all"                has "$(prefs status)" "disabled="$'\n'

echo "-- enable while an update waits (updates ask)"
prefs updates ask >/dev/null
prefs disable 30 >/dev/null
echo "- another new line" >> "$SRC/40-verificacao.md"
check "enable warns the rule comes from the new version" has "$(prefs enable 30)" "note=enabled-from-new-version"
check "the waiting update is still not installed"    lacks "$(cat "$RULES/40-verificacao.md")" "another new line"
prefs apply >/dev/null
prefs updates auto >/dev/null

echo "-- hand edits and old configs"
echo "edit" >> "$RULES/20-como-trabalhar.md"
check "a hand edit is still detected"                has "$(prefs status)" "edited_by_hand=yes"
prefs apply >/dev/null
grep -v -e '^installed_target=' -e '^disabled=' "$CLAUDE_PLUGIN_DATA/config" > "$T/old" && mv "$T/old" "$CLAUDE_PLUGIN_DATA/config"
check "a config from before this feature is not a hand edit" has "$(prefs status)" "edited_by_hand=no"

echo "-- off keeps the list for later"
prefs disable 10 >/dev/null
prefs off >/dev/null
check "off removes the folder"                       [ ! -d "$RULES" ]
prefs on >/dev/null
check "on brings back all but the disabled rule"     [ "$(count)" = "$((TOTAL - 1))" ]
check "rule 10 is still off after on"                [ ! -e "$RULES/10-como-conversar.md" ]

echo "== $PASS passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
