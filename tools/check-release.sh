#!/bin/bash
# Look through every file that git would publish for anything private or not ours to share. Changes nothing.
# Private words of your own (a Wi-Fi name, for example) can go in device/private-words, one per line.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; bad=0; say() { echo "FOUND: $1"; bad=1; }
git ls-files -z --cached --others --exclude-standard > "$T/files"
P="$(id -un)|$(hostname)|/home/|/media/$(id -un)|10\.10\.10\.|192\.168\.|PRIVATE KEY|ssh-(ed25519|rsa) AAAA|7656119[0-9]{10}|([0-9a-f]{2}[: ]){5}[0-9a-f]{2}|DO_NOT_SHARE|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[a-z]{2,}"
[ ! -f device/serials ] || P="$P|$(cut -d' ' -f2 device/serials | paste -sd'|')"
[ ! -s device/private-words ] || P="$P|$(tr -s '[:space:]' '\n' < device/private-words | sed '/^$/d' | paste -sd'|')"
# known harmless: our name, example addresses, the made-up USB addresses, paths on the Edge, the kernel's own mail addresses
OK='CheyOps Research|02:ed:9e:00:00:0|aa:bb:cc:dd:ee:ff|/home/(steamos|\$)|t/home/|/home (included|is|onto|partition)|root@172\.16|edge-control@'
xargs -0 grep -snIiE "$P" -- < "$T/files" | grep -vE "^(tools/check-release\.sh|LICENSES/)|$OK" | grep -vE '^patches/.*(Signed-off-by|Author|MODULE_AUTHOR|Copyright|maintainers|<[^ >]+@[^ >]+>)' > "$T/hits" || true
[ ! -s "$T/hits" ] || { cut -c1-170 "$T/hits"; say "possibly private text (above)"; }
while IFS= read -r -d '' f; do
	case "$f" in
		*.png) ;;
		*.mbn|*.bin|*.fw|*.img|*.vdf|*.pub|*key|*known_hosts|*.apk|*.zst|*.so|*.ko) say "must stay here: $f" ;;
		*) [ -L "$f" ] || [ ! -s "$f" ] || grep -qI "" "$f" || say "binary file: $f" ;;
	esac
done < "$T/files"
python3 - "$T/files" <<'PY' || bad=1
import sys; from PIL import Image
for p in open(sys.argv[1], "rb").read().decode().split("\0"):
    if p.endswith(".png"):
        i = {k: str(v)[:60] for k, v in Image.open(p).info.items() if k not in ("dpi", "gamma", "srgb")}
        if i: print(p, "hidden data:", i); sys.exit(1)
PY
if git rev-parse -q --verify HEAD > /dev/null; then echo "names in the history: $(git log --format='%an <%ae>%n%cn <%ce>' | sort -u | paste -sd';')"; fi
[ $bad = 0 ] || { echo "NOT ready to publish"; exit 1; }
echo "$(tr -cd '\0' < "$T/files" | wc -c) files, nothing private found"
