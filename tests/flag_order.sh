#!/bin/bash
# Value-less header/footer flags must not consume the following argument.
# Usage: flag_order.sh BINARY OUTPUT_DIR

set -u

bin=${1:?binary required}
out=${2:?output directory required}
mkdir -p "$out"
failures=0

for flag in --header-line --footer-line; do
    for position in after-input before-input; do
        name="$flag $position"
        html="$out/in$flag-$position.html"
        # No .pdf suffix: WebEngine can load this leftover output as a page,
        # which is when a misparse writes the result over the input.
        pdf="$out/out$flag-$position.out"
        printf '<!doctype html><html><body><p>flag order</p></body></html>\n' > "$html"
        cp "$html" "$html.orig"
        printf '<p>stale</p>\n' > "$pdf"

        if [ "$position" = after-input ]; then
            args=("$html" "$flag" "$pdf")
        else
            args=("$flag" "$html" "$pdf")
        fi
        "$bin" --javascript-delay 0 "${args[@]}" > "$pdf.log" 2>&1
        status=$?

        if ! cmp -s "$html" "$html.orig"; then
            echo "FAIL: $name overwrote the input"
            failures=$((failures + 1))
        elif [ "$status" -ne 0 ] || [ "$(head -c 5 "$pdf")" != "%PDF-" ]; then
            echo "FAIL: $name did not write the output (exit $status)"
            cat "$pdf.log"
            failures=$((failures + 1))
        else
            echo "PASS: $name"
        fi
    done
done

exit "$failures"
