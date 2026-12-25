#!/usr/bin/env bash
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN="$ROOT/btl"

if [ ! -x "$BIN" ]; then
    echo "Compiler binary not found: $BIN (run make first)" >&2
    exit 2
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

passed=0
failed=0

run_case() {
    local category=$1 file=$2
    local out="$TMP/out" err="$TMP/err" rc=0
    local expect_rc expect_summary ok=1 reason=""

    if [ "$category" = "valid" ]; then
        expect_rc=0
    else
        expect_rc=1
    fi

    "$BIN" "$file" >"$out" 2>"$err" || rc=$?

    if [ "$rc" -ne "$expect_rc" ]; then
        ok=0
        reason="expected exit $expect_rc, got $rc"
    elif [ "$category" = "valid" ]; then
        if ! grep -Fq "Compilation successful." "$out"; then
            ok=0
            reason="missing success output"
        fi
    else
        case "$category" in
            lexical) expect_summary="Compilation failed. (lexical: 1, syntax: 0, semantic: 0)" ;;
            syntax) expect_summary="Compilation failed. (lexical: 0, syntax: 1, semantic: 0)" ;;
            semantic) expect_summary="Compilation failed. (lexical: 0, syntax: 0, semantic: 1)" ;;
        esac
        if ! grep -Fq "$expect_summary" "$err"; then
            ok=0
            reason="missing '$expect_summary' in stderr"
        fi
    fi

    local rel=${file#"$ROOT"/}
    if [ "$ok" -eq 1 ]; then
        printf 'PASS  %-42s exit=%d\n' "$rel" "$rc"
        passed=$((passed + 1))
    else
        printf 'FAIL  %-42s %s\n' "$rel" "$reason"
        printf '  stdout: %s\n' "$(tr '\n' ' ' < "$out")"
        printf '  stderr: %s\n' "$(tr '\n' ' ' < "$err")"
        failed=$((failed + 1))
    fi
}

for category in valid lexical syntax semantic; do
    for file in "$ROOT/tests/$category"/*.btl; do
        [ -e "$file" ] || continue
        run_case "$category" "$file"
    done
done

echo "Passed: $passed, Failed: $failed, Total: $((passed + failed))"
[ "$failed" -eq 0 ]
