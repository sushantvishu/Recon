#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="/home/path/to/your/folder/where/allurls/are/saved/under"   # <-- change this
INSCOPE="inscope_subdomains.txt"
OUTSCOPE="exclude_subdomains.txt"
OUTPUT="allurls.txt"

tmp_urls="$(mktemp)"
trap 'rm -f "$tmp_urls"' EXIT

# 1) Extract URLs from all .txt files up to depth 5
find "$BASE_DIR" -maxdepth 5 -type f -name "*.txt" -print0 \
  | xargs -0 cat 2>/dev/null \
  | grep -aEo 'https?://[^[:space:]"'\''<>]+' \
  | sed 's/[)\],.]*$//' \
  | sort -u > "$tmp_urls"

# Debug counts (helps when output is empty)
echo "[*] Extracted URLs: $(wc -l < "$tmp_urls")"
echo "[*] In-scope entries: $(wc -l < "$INSCOPE")"
echo "[*] Out-of-scope entries: $(wc -l < "$OUTSCOPE")"

# 2) Filter by scope using suffix logic (fast; no loops; handles deep subdomains)
awk -v INSCOPE="$INSCOPE" -v OUTSCOPE="$OUTSCOPE" '
function norm_host(s,   h) {
  s=tolower(s)
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
  sub(/^https?:\/\//, "", s)
  sub(/\/.*/, "", s)
  sub(/:.*/, "", s)          # drop port for matching (keep URL as-is)
  return s
}
function in_suffix_map(map, host,   t) {
  t=host
  while (1) {
    if (t in map) return 1
    if (sub(/^[^.]+\./, "", t) == 0) break
  }
  return 0
}
BEGIN {
  while ((getline l < INSCOPE) > 0) {
    h=norm_host(l)
    if (h!="") ins[h]=1
  }
  while ((getline l < OUTSCOPE) > 0) {
    h=norm_host(l)
    if (h!="") out[h]=1
  }
}
{
  url=$0
  host=norm_host(url)

  # Out-of-scope wins (suffix match)
  if (in_suffix_map(out, host)) next

  # In-scope (suffix match)
  if (in_suffix_map(ins, host)) print url
}
' "$tmp_urls" | sort -u > "$OUTPUT"

echo "[✓] Done. Output: $OUTPUT ($(wc -l < "$OUTPUT") URLs)"
