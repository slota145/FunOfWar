#!/usr/bin/env bash
# Runs every headless test (tests/test_*.gd) and sums up. Used by CI and on Linux.
# A test fails on a non-zero exit code, a FAIL line, or a script error printed by Godot.
# Usage: tests/run_tests.sh [path to godot]   (default: $GODOT or "godot")
set -uo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
godot="${1:-${GODOT:-godot}}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

echo "Importing resources..."
"$godot" --headless --path "$project" --import >"$out/import.txt" 2>&1 || true

failed=0
for test in "$project"/tests/test_*.gd; do
    name="$(basename "$test")"
    [[ "$name" == "test_base.gd" ]] && continue
    args=()
    [[ "$name" == "test_updater.gd" ]] && args=(-- --with-updates)
    timeout 180 "$godot" --headless --path "$project" -s "res://tests/$name" "${args[@]}" >"$out/$name.txt" 2>&1
    code=$?
    errors="$(grep -E "SCRIPT ERROR|Parse Error|Failed to load script|Attempted to|Error calling" "$out/$name.txt" | head -5)"
    if [[ $code -ne 0 || -n "$errors" ]] || grep -q "^FAIL" "$out/$name.txt"; then
        failed=$((failed + 1))
        echo "[FAIL] $name (exit $code)"
        grep -E "^FAIL" "$out/$name.txt" | sed 's/^/    /'
        [[ -n "$errors" ]] && echo "$errors" | sed 's/^/    /'
        [[ $code -ne 0 && $code -ne 1 ]] && tail -20 "$out/$name.txt" | sed 's/^/    /'
    else
        echo "[OK]   $name ($(grep -c "^OK" "$out/$name.txt") checks)"
    fi
done
echo
if [[ $failed -eq 0 ]]; then echo "All tests passed."; else echo "Failed: $failed"; fi
exit $failed
