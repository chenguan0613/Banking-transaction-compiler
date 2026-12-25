#!/usr/bin/env bash
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest="${1:-$root/tests/manifest.csv}"
exe="$root/btl"
tests_dir="$(dirname "$manifest")"

if [[ ! -f "$exe" ]]; then
    echo "btl not found. Build it first." >&2
    exit 2
fi

if [[ ! -f "$manifest" ]]; then
    echo "Manifest not found: $manifest" >&2
    exit 2
fi

trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

printf '%-36s %-8s %-13s %-8s %-11s %s\n' \
    "Test" "Expected" "ExpectedPhase" "Actual" "ActualPhase" "Result"

total=0
mismatches=0
first=1

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "${line//[[:space:]]/}" ]] && continue
    if (( first )); then
        first=0
        continue
    fi

    IFS=, read -r file expected error_phase _ <<< "$line"
    file="$(trim "$file")"
    expected="$(trim "$expected")"
    expected_phase="$(trim "$error_phase")"
    [[ -z "$expected_phase" ]] && expected_phase="-"

    total=$((total + 1))

    test_file="$tests_dir/$file"
    if [[ ! -f "$test_file" ]]; then
        printf '%-36s %-8s %-13s %-8s %-11s %s\n' \
            "$file" "$expected" "$expected_phase" "missing" "missing" "MISSING"
        mismatches=$((mismatches + 1))
        continue
    fi

    output="$("$exe" "$test_file" 2>&1)"
    exit_code=$?

    if (( exit_code == 0 )); then
        actual="accept"
        actual_phase="-"
    else
        actual="reject"
        if [[ "$output" == *"Lexical error at line"* ]]; then
            actual_phase="lexical"
        elif [[ "$output" == *"Syntax error at line"* ]]; then
            actual_phase="syntax"
        elif [[ "$output" == *"Semantic error at line"* ]]; then
            actual_phase="semantic"
        else
            actual_phase="unknown"
        fi
    fi

    if [[ "$expected" == "$actual" && "$expected_phase" == "$actual_phase" ]]; then
        result="OK"
    else
        result="MISMATCH"
        mismatches=$((mismatches + 1))
    fi

    printf '%-36s %-8s %-13s %-8s %-11s %s\n' \
        "$file" "$expected" "$expected_phase" "$actual" "$actual_phase" "$result"
done < "$manifest"

echo "Total: $total, mismatches: $mismatches"

if (( mismatches > 0 )); then
    exit 1
fi
