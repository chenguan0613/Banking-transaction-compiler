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

printf '%-34s %-8s %-8s %-5s %-28s %-8s %-9s %-5s %s\n' \
    "Test" "Expected" "Phase" "Line" "Text" "Actual" "ActPhase" "ActLine" "Result"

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

    IFS=, read -r file expected error_phase expected_line expected_text _ <<< "$line"
    file="$(trim "$file")"
    expected="$(trim "$expected")"
    expected_phase="$(trim "$error_phase")"
    expected_line="$(trim "$expected_line")"
    expected_text="$(trim "$expected_text")"
    [[ -z "$expected_phase" ]] && expected_phase="-"
    expected_line_display="${expected_line:--}"
    expected_text_display="${expected_text:--}"

    total=$((total + 1))

    test_file="$tests_dir/$file"
    if [[ ! -f "$test_file" ]]; then
        printf '%-34s %-8s %-8s %-5s %-28s %-8s %-9s %-5s %s\n' \
            "$file" "$expected" "$expected_phase" "$expected_line_display" \
            "$expected_text_display" "missing" "missing" "-" "MISSING"
        mismatches=$((mismatches + 1))
        continue
    fi

    output="$("$exe" "$test_file" 2>&1)"
    exit_code=$?

    actual=""
    actual_phase="-"
    actual_line=""
    actual_text=""

    if (( exit_code == 0 )); then
        actual="accept"
    elif (( exit_code == 1 )); then
        actual="reject"
        case "$output" in
            *"Lexical error at line"*) actual_phase="lexical" ;;
            *"Syntax error at line"*) actual_phase="syntax" ;;
            *"Semantic error at line"*) actual_phase="semantic" ;;
            *) actual_phase="unknown" ;;
        esac

        while IFS= read -r diagnostic; do
            diagnostic="${diagnostic%$'\r'}"
            if [[ "$diagnostic" =~ ^(Lexical|Syntax|Semantic)\ error\ at\ line\ ([0-9]+):\ (.*)$ ]]; then
                actual_line="${BASH_REMATCH[2]}"
                actual_text="${BASH_REMATCH[3]}"
                break
            fi
        done <<< "$output"
    else
        actual="runtime-error"
        actual_phase="unknown"
    fi
    actual_line_display="${actual_line:--}"

    result="OK"
    [[ "$expected" == "$actual" ]] || result="MISMATCH"
    [[ "$expected_phase" == "$actual_phase" ]] || result="MISMATCH"
    if [[ -n "$expected_line" && "$expected_line" != "$actual_line" ]]; then
        result="MISMATCH"
    fi
    if [[ -n "$expected_text" && "$actual_text" != *"$expected_text"* ]]; then
        result="MISMATCH"
    fi

    diagnostic_count=$(printf '%s\n' "$output" | grep -Ec '^(Lexical|Syntax|Semantic) error at line [0-9]+: ' || true)

    if [[ "$expected" == "accept" ]]; then
        if [[ "$output" != *"Compilation successful."* || "$output" == *"Compilation failed."* || $diagnostic_count -ne 0 ]]; then
            result="MISMATCH"
        fi
    elif [[ "$expected" == "reject" ]]; then
        if [[ "$output" != *"Compilation failed."* || "$output" == *"Compilation successful."* || $diagnostic_count -ne 1 ]]; then
            result="MISMATCH"
        fi

        if [[ -n "$expected_phase" && "$expected_phase" != "-" ]]; then
            if [[ "$output" =~ Compilation\ failed\.\ \(lexical:\ ([0-9]+),\ syntax:\ ([0-9]+),\ semantic:\ ([0-9]+)\) ]]; then
                lexical_count="${BASH_REMATCH[1]}"
                syntax_count="${BASH_REMATCH[2]}"
                semantic_count="${BASH_REMATCH[3]}"
                case "$expected_phase" in
                    lexical) [[ "$lexical_count" == "1" && "$syntax_count" == "0" && "$semantic_count" == "0" ]] || result="MISMATCH" ;;
                    syntax) [[ "$lexical_count" == "0" && "$syntax_count" == "1" && "$semantic_count" == "0" ]] || result="MISMATCH" ;;
                    semantic) [[ "$lexical_count" == "0" && "$syntax_count" == "0" && "$semantic_count" == "1" ]] || result="MISMATCH" ;;
                esac
            else
                result="MISMATCH"
            fi
        fi
    fi

    if [[ "$result" != "OK" ]]; then
        mismatches=$((mismatches + 1))
    fi

    printf '%-34s %-8s %-8s %-5s %-28s %-8s %-9s %-5s %s\n' \
        "$file" "$expected" "$expected_phase" "$expected_line_display" \
        "$expected_text_display" "$actual" "$actual_phase" \
        "$actual_line_display" "$result"
done < "$manifest"

if (( total == 0 )); then
    echo "No test cases found in manifest." >&2
    exit 2
fi

echo "Total: $total, mismatches: $mismatches"

if (( mismatches > 0 )); then
    exit 1
fi
