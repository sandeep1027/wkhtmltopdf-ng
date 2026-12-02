#!/bin/bash
# Pages may only read local files permitted by --enable-local-file-access
# or --allow. The input documents themselves are always readable.
# Usage: local_access.sh BINARY OUTPUT_DIR

set -u

bin=${1:?binary required}
out=${2:?output directory required}
rm -rf "$out"
mkdir -p "$out/input" "$out/allowed" "$out/secret"
out=$(cd "$out" && pwd -P)
failures=0

secret="$out/secret"
echo 'LEAKTEXT' > "$secret/text.txt"
echo 'document.body.insertAdjacentHTML("beforeend","<p>LEAKSCRIPT</p>")' > "$secret/script.js"
echo 'body::after{content:"LEAKCSS"}' > "$secret/style.css"
echo 'body::before{content:"ALLOWEDCSS"}' > "$out/allowed/style.css"
ln -s "$secret/text.txt" "$out/allowed/link.txt"
ln -s "$secret" "$out/allowed/linkdir"

page="$out/input/page.html"
cat > "$page" <<HTML
<!doctype html><html><head>
<link rel="stylesheet" href="file://$out/allowed/style.css">
<link rel="stylesheet" href="file://$secret/style.css">
</head><body><p>BODYTEXT</p>
<iframe src="file://$secret/text.txt"></iframe>
<iframe src="file://$out/allowed/../secret/text.txt"></iframe>
<iframe src="file://$out/allowed/link.txt"></iframe>
<iframe src="file://$out/allowed/linkdir/text.txt"></iframe>
<object data="file://$secret/text.txt" type="text/plain"></object>
<script>try{var x=new XMLHttpRequest();x.open("GET","file://$secret/text.txt",false);
x.send();if(x.responseText)document.body.insertAdjacentHTML("beforeend","<p>LEAKXHR</p>");}catch(e){}</script>
<script src="file://$secret/script.js"></script>
</body></html>
HTML

# check NAME REQUIRED_WORDS BINARY_ARGS...; the PDF path is appended last.
# Fails on a conversion error, a missing required word, or any LEAK marker.
check() {
    local name=$1 required=$2 pdf="$out/$1.pdf" text word missing=""
    shift 2
    if ! "$bin" --javascript-delay 400 "$@" "$pdf" > "$pdf.log" 2>&1; then
        echo "FAIL: $name (conversion failed)"
        cat "$pdf.log"
        failures=$((failures + 1))
        return
    fi
    text=$(gs -q -dNOPAUSE -dBATCH -sDEVICE=txtwrite -sOutputFile=- "$pdf")
    for word in $required; do
        grep -q "$word" <<< "$text" || missing="$missing $word"
    done
    if grep -q LEAK <<< "$text"; then
        echo "FAIL: $name leaked: $(grep -oE 'LEAK[A-Z]+' <<< "$text" | sort -u | tr '\n' ' ')"
        failures=$((failures + 1))
    elif [ -n "$missing" ]; then
        echo "FAIL: $name (missing:$missing)"
        failures=$((failures + 1))
    else
        echo "PASS: $name"
    fi
}

check default "BODYTEXT" "$page"
check disabled "BODYTEXT" --disable-local-file-access "$page"
check stdin "BODYTEXT" - < "$page"
check allow-excludes-others "BODYTEXT ALLOWEDCSS" --allow "$out/allowed" "$page"
check allow-keeps-input "BODYTEXT" --allow "$out/allowed" "$page" "$page"
check custom-header-keeps-input "BODYTEXT" --custom-header X-Test:1 "$page"

# Symlinked --allow roots and inputs must keep working.
ln -s "$out/allowed" "$out/allowed-alias"
ln -s "$page" "$out/input/alias.html"
check allow-symlinked-root "BODYTEXT ALLOWEDCSS" --allow "$out/allowed-alias" "$out/input/alias.html"

exit "$failures"
