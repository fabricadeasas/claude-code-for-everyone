#!/usr/bin/env bash
# Tests for scripts/guard-git.sh (the git safety guard).
#
# Builds throwaway repositories in a temporary folder: a clean one, one with
# unsaved changes and one with a .env file. Then feeds the guard hook inputs and
# checks the exit code (0 = allowed, 2 = blocked), including commands that touch
# a repository other than the conversation folder, and the switches that turn
# checks off (written through preferences.sh guard ...).
#
# Usage: bash tests/guard-git.test.sh [path/to/guard-git.sh]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
GUARD="${1:-$HERE/../scripts/guard-git.sh}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null
# The switches are read from the plugin data folder: use a throwaway one, never the real one.
export CLAUDE_PLUGIN_DATA="$T/data" CLAUDE_CONFIG_DIR="$T/home/.claude"
unset CLAUDE_PLUGIN_ROOT
PREFS="$(dirname "$GUARD")/preferences.sh"
prefs() { bash "$PREFS" "$@" 2>&1; }

for d in clean dirty secret example public mixed other; do
  mkdir -p "$T/$d"
  (cd "$T/$d" && git init -q -b main && git config user.email t@t && git config user.name t && echo a > a && git add a && git commit -qm first)
done
echo changed > "$T/dirty/a"
echo "KEY=x" > "$T/secret/.env"
echo "KEY=" > "$T/example/.env.example"
echo "VITE_X=1" > "$T/public/.env.production"
echo "VITE_X=1" > "$T/mixed/.env.production"; echo "KEY=x" > "$T/mixed/.env"
echo "VITE_X=1" > "$T/other/.env.production"

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\n'/\\n}"; s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

PASS=0; FAILED=0
run() { # cwd-repo command expected-exit
  local cwd json rc ok label
  cwd="$(cygpath -m "$T/$1" 2>/dev/null || echo "$T/$1")"
  json=$(printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$(json_escape "$2")" "$cwd")
  printf '%s' "$json" | bash "$GUARD" >/dev/null 2>&1; rc=$?
  if [ "$rc" = "$3" ]; then ok=ok; PASS=$((PASS + 1)); else ok=FAIL; FAILED=$((FAILED + 1)); fi
  label="${2//$'\n'/ ⏎ }"; label="${label//$T/<T>}"; label="${label//$(cygpath -w "$T" 2>/dev/null || echo "$T")/<T>}"
  printf '%-4s %-8s %-62.62s exit=%s (want %s)\n' "$ok" "$1" "$label" "$rc" "$3"
}
F=force; H=hard
D="$T/dirty"; C="$T/clean"; S="$T/secret"
SW="$(cygpath -w "$S" 2>/dev/null || echo "$S")"

echo "-- versions in the cloud"
run clean  "git push --$F"                            2
run clean  "git push -f origin feat"                  2
run clean  "git push --$F-with-lease"                 2
run clean  "git push origin +main"                    2
run clean  "git push origin :feat"                    2
run clean  "git push --delete origin feat"            2
run clean  "git push -u origin feat"                  0
run clean  "rm -f x && git push origin feat"          0

echo "-- unsaved work"
run clean  "git reset --$H"                           2
run clean  "git reset --soft HEAD~1"                  0
run clean  "git clean -fd"                            2
run clean  "git clean -n"                             0
run clean  "git stash drop"                           2
run clean  "git stash"                                0
run clean  "git branch -D feat"                       2
run clean  "git branch -d feat"                       0
run dirty  "git checkout -- a"                        2
run clean  "git checkout -- a"                        0
run dirty  "git restore a"                            2
run dirty  "git restore --staged a"                   0
run dirty  "git checkout feat"                        0

echo "-- passwords and keys"
run secret "git add ."                                2
run secret "git commit -m x"                          2
run example "git add ."                               0
run clean  "git commit -m x"                          0

echo "-- another folder"
run clean  "git -C \"$D\" checkout -- ."              2
run dirty  "git -C \"$C\" checkout -- ."              0
run clean  "cd \"$D\" && git restore a"               2
run dirty  "cd \"$C\" && git restore a"               0
run clean  "git -C \"$S\" add ."                      2
run secret "git -C \"$C\" commit -m x"                0
run secret "cd \"$C\"; git add ."                     0
run clean  "R=\"$S\"; git -C \"\$R\" commit -m x"     2
run clean  "Set-Location \"$SW\"; git add ."          2
run secret "git -C \"\$NOT_SET_ANYWHERE\" add ."      0
run clean  "git -C \"\$NOT_SET_ANYWHERE\" reset --$H" 2

echo "-- text that is not a command"
run clean  "git commit -m \"never run git reset --$H or git push --$F\"" 0
run clean  "cat > f.sh <<'EOF'
git push --$F
EOF"                                                  0
run clean  "bash <<'EOF'
git push --$F
EOF"                                                  2
run clean  "# git reset --$H"                         0

check() { # description, then a command that must succeed
  if "${@:2}" >/dev/null 2>&1; then echo "ok   $1"; PASS=$((PASS + 1)); else echo "FAIL $1"; FAILED=$((FAILED + 1)); fi
}
has() { printf '%s' "$1" | grep -qF -- "$2"; }
guard_says() { # cwd-repo command: what the guard tells Claude
  local cwd
  cwd="$(cygpath -m "$T/$1" 2>/dev/null || echo "$T/$1")"
  printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$(json_escape "$2")" "$cwd" | bash "$GUARD" 2>&1 >/dev/null
}
lacks_guard() { ! has "$(prefs session-start)" "trava do git"; }
blocked_names_only_env() { local say; say="$(guard_says mixed "git add .")"; has "$say" ": .env " && ! has "$say" ".env.production"; }

echo "-- switches: default is every check on"
check "status with no file says all on"              has "$(prefs guard)" "guard=on"
run public "git add ."                                2

echo "-- switches: whole guard off"
check "guard off answers off"                        has "$(prefs guard off)" "guard=off"
run clean  "git push --$F"                            0
run clean  "git reset --$H"                           0
run dirty  "git checkout -- a"                        0
run secret "git add ."                                0
check "session start tells Claude what is off"       has "$(prefs session-start)" "desligadas pela pessoa, que não bloqueiam mais nada: force-push, discard, secrets"

echo "-- switches: back on"
check "guard on answers on"                          has "$(prefs guard on)" "guard=on"
run clean  "git push --$F"                            2
run clean  "git reset --$H"                           2
run secret "git add ."                                2
check "session start is quiet about the guard"       lacks_guard

echo "-- switches: only secrets off"
check "guard off secrets is partial"                 has "$(prefs guard off secrets)" "secrets=off"
run secret "git add ."                                0
run secret "git commit -m x"                          0
run clean  "git push --$F"                            2
run clean  "git push --delete origin feat"            2
run clean  "git reset --$H"                           2
run dirty  "git checkout -- a"                        2
check "status lists it"                              has "$(prefs status)" "guard_off=secrets"
check "guard on secrets turns it back on"            has "$(prefs guard on secrets)" "guard=on"
run secret "git add ."                                2

echo "-- switches: one check at a time"
prefs guard off discard >/dev/null
run clean  "git reset --$H"                           0
run clean  "git push --$F"                            2
run secret "git add ."                                2
prefs guard off force-push >/dev/null
run clean  "git push --$F"                            0
check "two checks off, in a fixed order"             has "$(prefs guard)" "discard=off"$'
'"secrets=on"
check "status shows both"                            has "$(prefs status)" "guard_off=force-push discard"
prefs guard on >/dev/null
run clean  "git reset --$H"                           2
check "an unknown check is refused"                  has "$(prefs guard off passwords)" "Unknown guard check"
check "a refused check changes nothing"              has "$(prefs guard)" "guard=on"

echo "-- switches: one file of one project allowed"
PUB="$(cygpath -m "$T/public" 2>/dev/null || echo "$T/public")"
check "allow answers with the file"                  has "$(cd "$T/public" && prefs guard allow .env.production)" "/public/.env.production"
run public "git add ."                                0
run public "git commit -m x"                          0
run other  "git add ."                                2
check "allow in another project"                     has "$(prefs guard allow "$T/mixed/.env.production")" "/mixed/.env.production"
run mixed  "git add ."                                2
check "the block names only the file still caught"   blocked_names_only_env
check "only .env files take an exception"            has "$(cd "$T/public" && prefs guard allow a)" "needs no exception"
check "a folder outside git is refused"              has "$(prefs guard allow "$T/.env")" "Not inside a git project"
check "disallow takes the file back"                 has "$(cd "$T/public" && prefs guard disallow .env.production)" "guard=on"
run public "git add ."                                2
check "the other project keeps its exception"        has "$(prefs guard)" "/mixed/.env.production"

echo "-- switches: a plugin without the guard refuses them"
mkdir -p "$T/noguard/scripts" && cp "$PREFS" "$T/noguard/scripts/"
check "guard commands are refused"                   has "$(bash "$T/noguard/scripts/preferences.sh" guard off 2>&1)" "has no git guard"

echo "== $PASS passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
