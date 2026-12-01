#!/usr/bin/env bash
#
# Keeps a Fábrica de Asas plugin's rules installed in the user's rules folder
# (~/.claude/rules/<plugin name>/), where Claude Code loads them natively at
# the start of every session, with no size cap.
#
# The plugin ships the rules in ./rules. This script copies them to the rules
# folder according to the student's choices, stored in ${CLAUDE_PLUGIN_DATA}/config:
#
#   preferences = on | off          off removes the folder, so only the student's own CLAUDE.md applies
#   updates     = auto | ask | manual
#                 auto   copies every new version as soon as the plugin brings it
#                 ask    keeps the accepted version and asks the student at session start
#                 manual keeps the accepted version until the student asks to update
#   disabled    = space-separated rule codes (the two-digit file prefix, e.g. "10 50")
#                 that are never copied. A snapshot of each disabled rule, as it was
#                 when it was turned off, lives in ${CLAUDE_PLUGIN_DATA}/disabled/ so a
#                 later plugin version that changes it can be reported and diffed.
#
# Usage:
#   preferences.sh session-start          SessionStart hook: sync and print the hook JSON
#   preferences.sh status                 human-readable state
#   preferences.sh diff                   what changes between the installed and the new version
#   preferences.sh apply                  install the version the plugin brings now
#   preferences.sh decline                do not ask again about the version the plugin brings now
#   preferences.sh on | off               turn this plugin's preferences on or off
#   preferences.sh disable <code>...      stop copying the given rules (e.g. disable 10 50)
#   preferences.sh enable <code>...       copy the given rules again
#   preferences.sh rules                  list the rule codes, files and whether each is on
#   preferences.sh disabled-ack           the person was told a disabled rule changed; stop reporting it
#   preferences.sh updates <mode>         auto | ask | manual
#   preferences.sh guard [status]         which checks of the git guard are on, and the allowed files
#   preferences.sh guard off [check...]   turn the git guard off, whole or only the given checks
#   preferences.sh guard on [check...]    turn the git guard back on, whole or only the given checks
#                                         checks: force-push | discard | secrets
#   preferences.sh guard allow <file>...  let the secrets check save this one .env file of this project
#   preferences.sh guard disallow <file>... undo allow
#
# The git guard (scripts/guard-git.sh, a PreToolUse hook) reads its switches from
# ${CLAUDE_PLUGIN_DATA}/guard; unlike the rules, they take effect at once. Plugins
# that share this script but have no guard-git.sh refuse the guard commands.
#
# Rules written by this script take effect in the NEXT session: Claude Code
# reads the rules folder before SessionStart hooks run.

set -u

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

# Converts a Windows path (C:\Users\...) to the form Git Bash expects; no-op elsewhere.
to_unix_path() {
    if [ -n "$1" ] && command -v cygpath >/dev/null 2>&1; then
        cygpath -u "$1"
    else
        printf '%s' "$1"
    fi
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(to_unix_path "${CLAUDE_PLUGIN_ROOT:-$SCRIPT_DIR/..}")"
SOURCE_DIR="$PLUGIN_ROOT/rules"
CONFIG_HOME="$(to_unix_path "${CLAUDE_CONFIG_DIR:-$HOME/.claude}")"

# The same script serves every Fábrica de Asas plugin: names come from the plugin manifest.
manifest_field() {
    grep -o -E "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$PLUGIN_ROOT/.claude-plugin/plugin.json" 2>/dev/null |
        head -n 1 |
        sed -E 's/.*:[[:space:]]*"([^"]*)"$/\1/'
}
PLUGIN_NAME="$(manifest_field name)"
PLUGIN_NAME="${PLUGIN_NAME:-fabrica-de-asas}"
LABEL="$(manifest_field displayName)"
LABEL="${LABEL:-$PLUGIN_NAME}"

TARGET_DIR="$CONFIG_HOME/rules/$PLUGIN_NAME"
# Fallback matches the data folder Claude Code creates for <plugin>@fabricadeasas.
DATA_DIR="$(to_unix_path "${CLAUDE_PLUGIN_DATA:-$CONFIG_HOME/plugins/data/$PLUGIN_NAME-fabricadeasas}")"
CONFIG_FILE="$DATA_DIR/config"
SNAPSHOT_DIR="$DATA_DIR/disabled"
GUARD_FILE="$DATA_DIR/guard"
GUARD_SCRIPT="$PLUGIN_ROOT/scripts/guard-git.sh"
GUARD_CHECKS="force-push discard secrets"

MARKER="$(printf '%s' "$PLUGIN_NAME" | tr 'a-z-' 'A-Z_')_ATIVO"
SKILL="$PLUGIN_NAME:preferencias"

# ---------------------------------------------------------------------------
# Config (key=value lines, so no JSON parser is needed)
# ---------------------------------------------------------------------------

PREFERENCES="on"
UPDATES="auto"
INSTALLED=""
DECLINED=""
DISABLED=""
# Fingerprint of the rules folder as this script last wrote it (used to spot hand edits).
INSTALLED_TARGET=""

load_config() {
    [ -f "$CONFIG_FILE" ] || return 0
    local key value
    while IFS='=' read -r key value || [ -n "$key" ]; do
        value="${value%$'\r'}"
        case "$key" in
            preferences) PREFERENCES="$value" ;;
            updates) UPDATES="$value" ;;
            installed) INSTALLED="$value" ;;
            declined) DECLINED="$value" ;;
            disabled) DISABLED="$value" ;;
            installed_target) INSTALLED_TARGET="$value" ;;
        esac
    done < "$CONFIG_FILE"
}

save_config() {
    mkdir -p "$DATA_DIR" || return 1
    printf 'preferences=%s\nupdates=%s\ninstalled=%s\ndeclined=%s\ndisabled=%s\ninstalled_target=%s\n' \
        "$PREFERENCES" "$UPDATES" "$INSTALLED" "$DECLINED" "$DISABLED" "$INSTALLED_TARGET" > "$CONFIG_FILE.tmp" &&
        mv -f "$CONFIG_FILE.tmp" "$CONFIG_FILE"
}

# ---------------------------------------------------------------------------
# Rules
# ---------------------------------------------------------------------------

# Fingerprint of a rules folder: file names and contents, line endings ignored.
rules_hash() {
    local dir="$1" file
    [ -d "$dir" ] || { echo ""; return; }
    for file in "$dir"/*.md; do
        [ -f "$file" ] || continue
        printf '%s\n' "${file##*/}"
        tr -d '\r' < "$file"
    done | cksum | cut -d' ' -f1
}

# Path of the rule whose file name starts with code $1 inside folder $2; fails if there is none.
rule_file() {
    local file
    for file in "$2/$1"-*.md; do
        [ -f "$file" ] && { printf '%s' "$file"; return 0; }
    done
    return 1
}

is_disabled() {
    case " $DISABLED " in *" $1 "*) return 0 ;; esac
    return 1
}

# Deletes the file of rule $1 from folder $2, if there is one.
remove_rule_file() {
    local file
    file="$(rule_file "${1:?}" "${2:?}")" || return 0
    rm -f -- "$file"
}

# Codes of disabled rules that the plugin changed (or removed) since they were turned off.
disabled_changes() {
    local code source snapshot changed=""
    for code in $DISABLED; do
        snapshot="$(rule_file "$code" "$SNAPSHOT_DIR")" || snapshot=""
        if ! source="$(rule_file "$code" "$SOURCE_DIR")"; then
            changed="$changed $code"
        elif [ -z "$snapshot" ] || ! diff -q --strip-trailing-cr "$snapshot" "$source" >/dev/null 2>&1; then
            changed="$changed $code"
        fi
    done
    printf '%s' "${changed# }"
}

# Records the plugin's current text of disabled rule $1 as the reference for later changes.
snapshot_rule() {
    local source
    mkdir -p "$SNAPSHOT_DIR" || return 1
    remove_rule_file "$1" "$SNAPSHOT_DIR"
    source="$(rule_file "$1" "$SOURCE_DIR")" || return 0
    cp "$source" "$SNAPSHOT_DIR/"
}

# Refuses to touch anything that is not our own folder.
assert_safe_target() {
    printf '%s' "$PLUGIN_NAME" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' ||
        { echo "Invalid plugin name in the manifest: '$PLUGIN_NAME'" >&2; return 1; }
    case "$TARGET_DIR" in
        */rules/"$PLUGIN_NAME") return 0 ;;
        *) echo "Refusing to write outside the rules folder: $TARGET_DIR" >&2; return 1 ;;
    esac
}

# Copies the plugin rules into place atomically (temp folder, then swap).
install_rules() {
    assert_safe_target || return 1
    [ -d "$SOURCE_DIR" ] || { echo "Plugin rules not found in $SOURCE_DIR" >&2; return 1; }
    local staging="$TARGET_DIR.staging" file name
    rm -rf "$staging"
    mkdir -p "$staging" || return 1
    for file in "$SOURCE_DIR"/*.md; do
        [ -f "$file" ] || continue
        name="${file##*/}"
        is_disabled "${name%%-*}" && continue
        cp "$file" "$staging"/ || return 1
    done
    rm -rf "$TARGET_DIR" && mv "$staging" "$TARGET_DIR" || return 1
    INSTALLED="$(rules_hash "$SOURCE_DIR")"
    INSTALLED_TARGET="$(rules_hash "$TARGET_DIR")"
    DECLINED=""
    save_config
}

remove_rules() {
    assert_safe_target || return 1
    rm -rf "$TARGET_DIR" "$TARGET_DIR.staging"
    INSTALLED=""
    INSTALLED_TARGET=""
    save_config
}

# ---------------------------------------------------------------------------
# SessionStart hook output
# ---------------------------------------------------------------------------

json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/}"
    s="${s//$'\t'/\\t}"
    printf '%s' "$s"
}

# Appended to every SessionStart message (set by session_start).
EXTRA_CONTEXT=""
EXTRA_NOTICE=""

# $1 = context for Claude, $2 = optional notice shown to the student.
emit() {
    local context="$1$EXTRA_CONTEXT" notice="${2:-}"
    if [ -n "$EXTRA_NOTICE" ]; then
        notice="${notice:+$notice }$EXTRA_NOTICE"
    fi
    printf '{'
    if [ -n "$notice" ]; then
        printf '"systemMessage":"%s",' "$(json_escape "$notice")"
    fi
    printf '"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
        "$(json_escape "$context")"
}

active_context() {
    printf '%s: as preferências do plugin %s (pasta ~/.claude/rules/%s/) estão ativas nesta conversa. Atualizações: %s.' \
        "$MARKER" "$LABEL" "$PLUGIN_NAME" "$UPDATES"
}

session_start() {
    load_config
    guard_context

    if [ "$PREFERENCES" = "off" ]; then
        [ -d "$TARGET_DIR" ] && remove_rules
        emit "As preferências do plugin $LABEL estão desligadas por escolha da pessoa. Não aplique o que elas diziam; vale o CLAUDE.md dela. Para religar, use a skill $SKILL."
        return
    fi

    local available changed code
    available="$(rules_hash "$SOURCE_DIR")"

    if [ -n "$DISABLED" ]; then
        EXTRA_CONTEXT="$EXTRA_CONTEXT Regras desligadas pela pessoa, que não estão na pasta e não valem: ${DISABLED// /, }."
        changed="$(disabled_changes)"
        if [ -n "$changed" ]; then
            EXTRA_CONTEXT="$EXTRA_CONTEXT A versão atual do plugin mudou ou tirou a(s) regra(s) ${changed// /, }, que a pessoa desligou. Na sua primeira resposta, avise em uma frase e ofereça mostrar o que mudou (comando diff da skill $SKILL), para ela decidir se religa. Depois de avisar, rode o comando disabled-ack da skill, para não avisar de novo."
            EXTRA_NOTICE="$LABEL: mudou uma regra que você desligou (${changed// /, })."
        fi
    fi

    if [ ! -d "$TARGET_DIR" ] || [ -z "$INSTALLED" ]; then
        if install_rules; then
            emit "As preferências do plugin $LABEL acabaram de ser instaladas e só passam a valer a partir da próxima conversa. Se fizer sentido, avise a pessoa disso uma vez, em uma frase. Na mesma ocasião, confira se a atualização automática do plugin está ligada, como explica a skill $SKILL (seção \"Atualização do plugin\"), e ofereça ligar se não estiver." \
                "$LABEL: preferências instaladas. Elas valem a partir da próxima conversa."
        else
            emit "Não foi possível instalar as preferências do plugin $LABEL na pasta ~/.claude/rules/$PLUGIN_NAME/. Avise a pessoa em linguagem simples e ofereça investigar com a skill $SKILL." \
                "$LABEL: não consegui instalar as preferências."
        fi
        return
    fi

    if [ "$INSTALLED" = "$available" ]; then
        emit "$(active_context)"
        return
    fi

    case "$UPDATES" in
        ask)
            if [ "$DECLINED" = "$available" ]; then
                emit "$(active_context)"
            else
                emit "$(active_context) Há uma versão nova das preferências do plugin $LABEL, e a pessoa pediu para ser consultada antes de atualizar. Na sua primeira resposta desta conversa, pergunte em uma frase se ela quer trazer as novidades agora e ofereça mostrar o que mudou. Para mostrar, aplicar ou recusar, use a skill $SKILL." \
                    "$LABEL: há uma atualização das preferências."
            fi
            ;;
        manual)
            emit "$(active_context) Existe uma versão nova das preferências, mas a pessoa escolheu atualizar só quando pedir. Não ofereça a atualização por conta própria."
            ;;
        *)
            if install_rules; then
                emit "$(active_context) As preferências acabaram de ser atualizadas e as novidades valem a partir da próxima conversa. Se a pessoa perguntar o que mudou, use a skill $SKILL." \
                    "$LABEL: preferências atualizadas. As novidades valem a partir da próxima conversa."
            else
                emit "$(active_context) A atualização automática das preferências falhou. Avise a pessoa em linguagem simples e ofereça investigar com a skill $SKILL." \
                    "$LABEL: não consegui atualizar as preferências."
            fi
            ;;
    esac
}

# ---------------------------------------------------------------------------
# Commands used by the preferencias skill (plain text output for Claude)
# ---------------------------------------------------------------------------

status() {
    load_config
    local available installed_now state
    available="$(rules_hash "$SOURCE_DIR")"
    installed_now="$(rules_hash "$TARGET_DIR")"
    if [ "$PREFERENCES" = "off" ]; then
        state="off"
    elif [ ! -d "$TARGET_DIR" ]; then
        state="not-installed"
    elif [ "$INSTALLED" = "$available" ]; then
        state="up-to-date"
    else
        state="update-available"
    fi
    echo "preferences=$PREFERENCES"
    echo "updates=$UPDATES"
    echo "state=$state"
    # Configs written before rules could be disabled have no installed_target; then the
    # folder was a plain copy of the source, whose fingerprint is INSTALLED.
    local expected="${INSTALLED_TARGET:-$INSTALLED}"
    echo "edited_by_hand=$([ -n "$expected" ] && [ -d "$TARGET_DIR" ] && [ "$installed_now" != "$expected" ] && echo yes || echo no)"
    echo "disabled=$DISABLED"
    echo "disabled_changed=$(disabled_changes)"
    if [ -f "$GUARD_SCRIPT" ]; then
        load_guard
        echo "guard_off=$GUARD_OFF"
    fi
    echo "rules_folder=$TARGET_DIR"
    echo "plugin_rules=$SOURCE_DIR"
    echo "config_file=$CONFIG_FILE"
}

show_diff() {
    if [ ! -d "$TARGET_DIR" ]; then
        echo "Nothing installed yet; every file in $SOURCE_DIR is new."
        return 0
    fi
    load_config
    local code snapshot source excludes=()
    for code in $DISABLED; do excludes+=(--exclude="$code-*.md"); done
    diff -ru --strip-trailing-cr "${excludes[@]}" "$TARGET_DIR" "$SOURCE_DIR" && echo "No differences."
    # Disabled rules: what the plugin changed since the person turned them off.
    for code in $DISABLED; do
        snapshot="$(rule_file "$code" "$SNAPSHOT_DIR")" || snapshot=/dev/null
        source="$(rule_file "$code" "$SOURCE_DIR")" || source=/dev/null
        diff -q --strip-trailing-cr "$snapshot" "$source" >/dev/null 2>&1 && continue
        diff -u --strip-trailing-cr --label "disabled rule $code (when turned off)" \
            --label "disabled rule $code (plugin now)" "$snapshot" "$source"
    done
    return 0
}

# disabled_ack: the person was told about the changed disabled rules; the plugin's
# current text becomes the new reference, so the change is reported only once.
ack_disabled() {
    load_config
    local code
    for code in $(disabled_changes); do snapshot_rule "$code" || return 1; done
    echo "disabled_changed="
}

# Lists every rule the plugin brings: code, on/off and file.
list_rules() {
    load_config
    local file name code
    for file in "$SOURCE_DIR"/*.md; do
        [ -f "$file" ] || continue
        name="${file##*/}"; code="${name%%-*}"
        printf '%s\t%s\t%s\n' "$code" "$(is_disabled "$code" && echo off || echo on)" "$name"
    done
}

# Validates a rule code given by the person; prints the reason when it is not usable.
check_code() {
    printf '%s' "$1" | grep -Eq '^[0-9]{2}$' ||
        { echo "Invalid rule code: '$1' (use the two digits, e.g. 10)" >&2; return 1; }
    [ "$1" = "00" ] &&
        { echo "Rule 00 explains the folder itself and cannot be disabled; use 'off' to turn everything off." >&2; return 1; }
    rule_file "$1" "$SOURCE_DIR" >/dev/null ||
        { echo "No rule with code $1 in this plugin." >&2; return 1; }
}

# disable|enable <code>...: updates the list, the snapshots and the installed folder.
toggle_rules() {
    local action="$1" code source
    shift
    [ $# -gt 0 ] || { echo "Use: $action <code>... (e.g. $action 10 50)" >&2; return 1; }
    for code in "$@"; do check_code "$code" || return 1; done
    load_config
    for code in "$@"; do
        if [ "$action" = disable ]; then
            is_disabled "$code" || DISABLED="${DISABLED:+$DISABLED }$code"
            snapshot_rule "$code" || return 1
            [ -d "$TARGET_DIR" ] && remove_rule_file "$code" "$TARGET_DIR"
        else
            DISABLED="$(printf '%s\n' $DISABLED | grep -vx "$code" | tr '\n' ' ')"
            DISABLED="${DISABLED% }"
            remove_rule_file "$code" "$SNAPSHOT_DIR"
            if [ "$PREFERENCES" = on ] && [ -d "$TARGET_DIR" ]; then
                source="$(rule_file "$code" "$SOURCE_DIR")"
                cp "$source" "$TARGET_DIR"/ || return 1
                [ "$INSTALLED" = "$(rules_hash "$SOURCE_DIR")" ] ||
                    echo "note=enabled-from-new-version (an update is pending; rule $code came from the plugin's new version)"
            fi
        fi
    done
    [ -d "$TARGET_DIR" ] && INSTALLED_TARGET="$(rules_hash "$TARGET_DIR")"
    save_config && echo "disabled=$DISABLED" && echo "Takes effect in the next session."
}

set_updates() {
    case "${1:-}" in
        auto | ask | manual) ;;
        *) echo "Use: updates auto | ask | manual" >&2; return 1 ;;
    esac
    load_config
    UPDATES="$1"
    DECLINED=""
    save_config && echo "updates=$UPDATES"
}

# ---------------------------------------------------------------------------
# Git guard switches. guard-git.sh reads ${CLAUDE_PLUGIN_DATA}/guard on every git
# command, so a change here takes effect at once. Lines:
#   off=<check> <check>...   checks that do not run
#   allow=<repo>/<path>      a .env file the secrets check lets through
# Turning a check off is all or nothing on this computer; allow is the narrow
# exception for one file of one project (e.g. a tracked .env.production that only
# holds public values). Allowed files live here, not in the project, so a project
# someone else wrote cannot switch the check off for itself.
# ---------------------------------------------------------------------------

GUARD_OFF=""
# Allowed files, one absolute path per line.
GUARD_ALLOWED=""

load_guard() {
    GUARD_OFF=""
    GUARD_ALLOWED=""
    [ -f "$GUARD_FILE" ] || return 0
    local key value
    while IFS='=' read -r key value || [ -n "$key" ]; do
        value="${value%$'\r'}"
        case "$key" in
            off) GUARD_OFF="$value" ;;
            allow) [ -n "$value" ] && GUARD_ALLOWED="$GUARD_ALLOWED$value"$'\n' ;;
        esac
    done < "$GUARD_FILE"
}

save_guard() {
    mkdir -p "$DATA_DIR" || return 1
    {
        printf 'off=%s\n' "$GUARD_OFF"
        printf '%s' "$GUARD_ALLOWED" | while IFS= read -r path; do
            [ -n "$path" ] && printf 'allow=%s\n' "$path"
        done
    } > "$GUARD_FILE.tmp" && mv -f "$GUARD_FILE.tmp" "$GUARD_FILE"
}

guard_check_off() {
    case " $GUARD_OFF " in *" $1 "*) return 0 ;; esac
    return 1
}

# Absolute path of file $1 spelled the way guard-git.sh builds it: the repository
# root as "git rev-parse --show-toplevel" prints it, plus the path inside it.
guard_file_key() {
    local path dir base top prefix
    path="$(to_unix_path "$1")"
    dir="$(dirname -- "$path")"
    base="$(basename -- "$path")"
    printf '%s' "$base" | grep -Eq '^\.env(\..+)?$' ||
        { echo "Only .env files are checked by the guard; '$1' needs no exception." >&2; return 1; }
    [ -d "$dir" ] || { echo "Folder not found: $dir" >&2; return 1; }
    top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" && [ -n "$top" ] ||
        { echo "Not inside a git project: $1" >&2; return 1; }
    prefix="$(git -C "$dir" rev-parse --show-prefix 2>/dev/null)"
    printf '%s/%s%s' "$top" "$prefix" "$base"
}

guard_status() {
    load_guard
    local check off=0 total=0
    for check in $GUARD_CHECKS; do
        total=$((total + 1))
        if guard_check_off "$check"; then off=$((off + 1)); echo "$check=off"; else echo "$check=on"; fi
    done
    if [ "$off" -eq 0 ]; then echo "guard=on"; elif [ "$off" -eq "$total" ]; then echo "guard=off"; else echo "guard=partial"; fi
    printf '%s' "$GUARD_ALLOWED" | while IFS= read -r path; do
        [ -n "$path" ] && echo "allowed=$path"
    done
    echo "guard_file=$GUARD_FILE"
}

# guard on|off [check...]: no check means every check, i.e. the whole guard.
guard_toggle() {
    local action="$1" check wanted new=""
    shift
    [ $# -gt 0 ] || set -- $GUARD_CHECKS
    for check in "$@"; do
        case " $GUARD_CHECKS " in
            *" $check "*) ;;
            *) echo "Unknown guard check: '$check' (use ${GUARD_CHECKS// / | })" >&2; return 1 ;;
        esac
    done
    load_guard
    # Rebuilt in the fixed order of GUARD_CHECKS, so the file reads the same every time.
    for check in $GUARD_CHECKS; do
        case " $* " in *" $check "*) wanted=yes ;; *) wanted=no ;; esac
        if [ "$wanted" = yes ]; then
            [ "$action" = off ] && new="$new $check"
        elif guard_check_off "$check"; then
            new="$new $check"
        fi
    done
    GUARD_OFF="${new# }"
    save_guard && guard_status && echo "Takes effect at once."
}

# guard allow|disallow <file>...: the one-file, one-project exception to the secrets check.
guard_allow() {
    local action="$1" file key
    shift
    [ $# -gt 0 ] || { echo "Use: guard $action <file>... (e.g. guard $action .env.production)" >&2; return 1; }
    load_guard
    for file in "$@"; do
        # disallow also takes the path exactly as status lists it, even if the project is gone.
        if [ "$action" = disallow ] && printf '%s' "$GUARD_ALLOWED" | grep -Fxq -- "$file"; then
            key="$file"
        else
            key="$(guard_file_key "$file")" || return 1
        fi
        GUARD_ALLOWED="$(printf '%s' "$GUARD_ALLOWED" | grep -Fxv -- "$key")"
        [ -n "$GUARD_ALLOWED" ] && GUARD_ALLOWED="$GUARD_ALLOWED"$'\n'
        [ "$action" = allow ] && GUARD_ALLOWED="$GUARD_ALLOWED$key"$'\n'
    done
    save_guard && guard_status && echo "Takes effect at once."
}

guard_command() {
    [ -f "$GUARD_SCRIPT" ] || { echo "This plugin has no git guard." >&2; return 1; }
    local action="${1:-status}"
    [ $# -gt 0 ] && shift
    case "$action" in
        status) guard_status ;;
        on | off) guard_toggle "$action" "$@" ;;
        allow | disallow) guard_allow "$action" "$@" ;;
        *)
            echo "Use: guard [status] | guard on|off [${GUARD_CHECKS// /|}]... | guard allow|disallow <file>..." >&2
            return 1
            ;;
    esac
}

# Tells Claude, at session start, which parts of the guard no longer protect anything.
guard_context() {
    [ -f "$GUARD_SCRIPT" ] || return 0
    load_guard
    [ -n "$GUARD_OFF" ] || return 0
    EXTRA_CONTEXT="$EXTRA_CONTEXT Partes da trava do git desligadas pela pessoa, que não bloqueiam mais nada: ${GUARD_OFF// /, }. Não conte com elas; cuide você do que protegiam."
}

main() {
    case "${1:-}" in
        session-start) session_start ;;
        status) status ;;
        diff) show_diff ;;
        apply)
            load_config
            [ "$PREFERENCES" = "off" ] && { echo "Preferences are off; run 'on' first." >&2; return 1; }
            install_rules && echo "Installed. Takes effect in the next session."
            ;;
        decline)
            load_config
            DECLINED="$(rules_hash "$SOURCE_DIR")"
            save_config && echo "Will not ask again about this version."
            ;;
        on)
            load_config
            PREFERENCES="on"
            install_rules && echo "On. Takes effect in the next session."
            ;;
        off)
            load_config
            PREFERENCES="off"
            remove_rules && echo "Off. Takes effect in the next session."
            ;;
        updates) set_updates "${2:-}" ;;
        disable | enable) toggle_rules "$@" ;;
        disabled-ack) ack_disabled ;;
        rules) list_rules ;;
        guard) shift; guard_command "$@" ;;
        *)
            echo "Use: session-start | status | diff | apply | decline | on | off | updates <auto|ask|manual> | disable <code>... | enable <code>... | disabled-ack | rules | guard [status|on|off|allow|disallow] ..." >&2
            return 1
            ;;
    esac
}

main "$@"
