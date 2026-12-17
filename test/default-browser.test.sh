#!/usr/bin/bash
# Behaviour test for `ujust default-browser` (§spec:default-browser). Runs
# the recipe with stubs for flatpak, xdg-mime and gum, so no Flatpak is
# queried and no mimeapps.list is written.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JUSTFILE="$ROOT/build_files/tilefin.just"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

STUB_BIN="$TMP/bin"
mkdir -p "$STUB_BIN"
# flatpak info <id> succeeds for each ID listed in $STUB_DIR/installed.
cat > "$STUB_BIN/flatpak" <<'STUB'
#!/usr/bin/bash
echo "flatpak $*" >> "$STUB_DIR/calls"
[ "$1" = "info" ] && grep -qxF "${*: -1}" "$STUB_DIR/installed"
STUB
# xdg-mime query reads $STUB_DIR/current; xdg-mime default records the call.
cat > "$STUB_BIN/xdg-mime" <<'STUB'
#!/usr/bin/bash
echo "xdg-mime $*" >> "$STUB_DIR/calls"
[ "$1" = "query" ] && cat "$STUB_DIR/current"
exit 0
STUB
# gum choose prints $STUB_PICK, or the --selected option when it is unset
# (set and empty models a cancelled menu).
cat > "$STUB_BIN/gum" <<'STUB'
#!/usr/bin/bash
echo "gum $*" >> "$STUB_DIR/calls"
sel=""
for a in "$@"; do case "$a" in --selected=*) sel="${a#--selected=}" ;; esac; done
echo "${STUB_PICK-$sel}"
STUB
chmod +x "$STUB_BIN"/*

fail=0
OUT=""; RC=0
ZEN=app.zen_browser.zen
FIREFOX=org.mozilla.firefox
TYPES=(x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml)

# reset <current default desktop ID or ""> <installed app ID>... : fresh stub state
reset() {
    STUB_DIR="$TMP/case.$RANDOM$RANDOM"
    mkdir -p "$STUB_DIR"
    : > "$STUB_DIR/calls"
    echo "$1" > "$STUB_DIR/current"; shift
    printf '%s\n' "$@" > "$STUB_DIR/installed"
    export STUB_DIR
}

# run <env assignments...> -- <recipe args...> : stdin is not a terminal
run() {
    local envs=()
    while [ "$1" != "--" ]; do envs+=("$1"); shift; done
    shift
    OUT="$(env PATH="$STUB_BIN:$PATH" "${envs[@]}" \
        just --justfile "$JUSTFILE" --working-directory "$ROOT" default-browser "$@" 2>&1 </dev/null)"
    # shellcheck disable=SC2034 # read inside the condition strings check() evals
    RC=$?
}

ok()   { printf 'ok   - %s\n' "$1"; }
bad()  { printf 'FAIL - %s\n' "$1"; printf '       output: %s\n' "$OUT" | head -5; fail=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
called() { grep -qE "(^| )$1( |$)" "$STUB_DIR/calls"; }
# set_to <app ID> : every web type was handed to that app, and no type to another
set_to() {
    local t
    for t in "${TYPES[@]}"; do
        grep -qxF "xdg-mime default $1.desktop $t" "$STUB_DIR/calls" || return 1
    done
    [ "$(grep -c '^xdg-mime default' "$STUB_DIR/calls")" = "${#TYPES[@]}" ]
}
offered_with() { grep -q -- "gum choose.*--selected=$1" "$STUB_DIR/calls"; }

reset "" $ZEN;                    run --
check "one browser installed: it becomes the default"     '[ $RC = 0 ] && set_to $ZEN && ! called gum'
reset "" $FIREFOX;                run --
check "Firefox alone becomes the default"                 '[ $RC = 0 ] && set_to $FIREFOX && ! called gum'

reset "" $ZEN $FIREFOX;           run --
check "two browsers: asks, with Zen selected"             '[ $RC = 0 ] && offered_with $ZEN && set_to $ZEN'
reset $FIREFOX.desktop $ZEN $FIREFOX; run --
check "two browsers: the current default stays selected"  '[ $RC = 0 ] && offered_with $FIREFOX && set_to $FIREFOX'
reset "" $ZEN $FIREFOX;           run STUB_PICK=$FIREFOX --
check "the browser picked is the one set"                 '[ $RC = 0 ] && set_to $FIREFOX'
reset "" $ZEN $FIREFOX;           run STUB_PICK= --
check "an empty pick changes nothing"                     '[ $RC = 0 ] && ! called "xdg-mime default"'

reset "" $ZEN $FIREFOX;           run -- $FIREFOX
check "a named browser is set without asking"             '[ $RC = 0 ] && set_to $FIREFOX && ! called gum'
reset "" $ZEN;                    run -- $FIREFOX
check "a named browser that is not installed fails"       '[ $RC != 0 ] && grep -q $FIREFOX <<<"$OUT" && ! called "xdg-mime default"'

reset "";                         run --
check "no browser installed: says so and changes nothing" '[ $RC = 0 ] && grep -qi "no browser" <<<"$OUT" && ! called "xdg-mime default"'

exit $fail
