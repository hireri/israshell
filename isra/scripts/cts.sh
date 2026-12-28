#!/bin/bash
set -euo pipefail

INPUT="${1:-}"
[[ -z "$INPUT" ]] && exit 0

if [[ -f "$INPUT" ]]; then
    IMG="$INPUT"
else
    IMG=$(mktemp --suffix=.png)
    trap 'rm -f "$IMG"' EXIT
    grim -g "$INPUT" "$IMG" 2>/dev/null || exit 0
fi

find /tmp -maxdepth 1 -name 'qs-cts-*.html' -mmin +5 -delete 2>/dev/null || true
HTML=$(mktemp /tmp/qs-cts-XXXXXX.html)

{
    cat <<'EOF'
<!doctype html>
<body style="background:#111">
<form id="f" method="POST" action="https://lens.google.com/v3/upload" enctype="multipart/form-data">
  <input id="i" type="file" name="encoded_image" hidden>
</form>
<script>
const dataUrl = `data:image/png;base64,
EOF
    base64 -w0 "$IMG"
    cat <<'EOF'
`.replace(/\s+/g, "");
fetch(dataUrl).then(r => r.blob()).then(blob => {
  const dt = new DataTransfer();
  dt.items.add(new File([blob], "image.png", { type: "image/png" }));
  document.getElementById("i").files = dt.files;
  document.getElementById("f").submit();
});
</script>
EOF
} > "$HTML"

setsid -f xdg-open "file://$HTML" >/dev/null 2>&1
