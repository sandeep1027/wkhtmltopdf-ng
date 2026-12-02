#!/bin/bash
# Slow pages must convert with the default --stop-slow-scripts setting.
# Usage: slow_load.sh BINARY OUTPUT_DIR

set -u

bin=${1:?binary required}
out=${2:?output directory required}
mkdir -p "$out"
failures=0

# Blocks page load for longer than the 2000 ms window.status budget.
busy='<script>var s=Date.now();while(Date.now()-s<2500){}</script>'
printf '<!doctype html><html><body><p>slow</p>%s</body></html>\n' "$busy" \
    > "$out/slow.html"
printf '<!doctype html><html><body><p>slow</p>%s<script>%s</script></body></html>\n' \
    "$busy" 'setTimeout(function(){window.status="slow-ready";},700);' \
    > "$out/slow-status.html"

expect_pdf() {
    local name=$1 pdf=$2
    shift 2
    rm -f "$pdf"
    if "$bin" "$@" "$pdf" > "$pdf.log" 2>&1 && [ "$(head -c 5 "$pdf")" = "%PDF-" ]; then
        echo "PASS: $name"
    else
        echo "FAIL: $name"
        cat "$pdf.log"
        failures=$((failures + 1))
    fi
}

expect_pdf "slow load without --window-status" "$out/slow.pdf" "$out/slow.html"
expect_pdf "--window-status budget starts after load" "$out/slow-status.pdf" \
    --window-status slow-ready "$out/slow-status.html"

# A status that never matches must still give up.
rm -f "$out/never.pdf"
if "$bin" --window-status never "$out/slow.html" "$out/never.pdf" > "$out/never.log" 2>&1; then
    echo "FAIL: unmatched --window-status (expected non-zero exit)"
    failures=$((failures + 1))
elif grep -q "timed out waiting for window.status" "$out/never.log"; then
    echo "PASS: unmatched --window-status times out"
else
    echo "FAIL: unmatched --window-status (wrong error)"
    cat "$out/never.log"
    failures=$((failures + 1))
fi

exit "$failures"
