#!/usr/bin/env bash
# Dump the whole flash of an ESP32 in 512 KB chunks.
#
# esptool checks every chunk with an MD5 digest; a chunk that fails is read again (up to
# four tries). The chunks are then joined and the complete image is verified against the
# chip. Useful when one long read keeps failing with "Corrupt data" on a flaky serial link.
#
# Usage: esp32-dump-chunked.sh <port> <output.bin> [baud] [flash-size-MB]
#   baud           default 230400
#   flash-size-MB  default 8
# Needs esptool 5 or newer on PATH (pip install esptool), or set ESPTOOL=/path/to/esptool.
# Re-running with the same output name resumes: chunks already read are kept.

set -uo pipefail

usage="usage: $0 <port> <output.bin> [baud] [flash-size-MB]"
PORT=${1:?$usage}
OUT=${2:?$usage}
BAUD=${3:-230400}
SIZE_MB=${4:-8}
ESPTOOL=${ESPTOOL:-esptool}

TOTAL=$((SIZE_MB * 1024 * 1024))
CHUNK=$((512 * 1024))
WORK="${OUT}.chunks"
mkdir -p "$WORK"

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi
}

for ((off = 0; off < TOTAL; off += CHUNK)); do
  c=$(printf '%s/%08x.bin' "$WORK" "$off")
  if [[ -s $c && $(wc -c <"$c") -eq $CHUNK ]]; then
    continue
  fi
  ok=0
  for try in 1 2 3 4; do
    rm -f "$c"
    if "$ESPTOOL" --chip esp32 -p "$PORT" -b "$BAUD" read-flash "$off" "$CHUNK" "$c" >"$WORK/last.log" 2>&1 \
      && [[ -s $c && $(wc -c <"$c") -eq $CHUNK ]]; then
      ok=1
      break
    fi
    printf 'chunk %#08x try %d failed: %s\n' "$off" "$try" \
      "$(tr '\r' '\n' <"$WORK/last.log" | grep -iE 'error|fatal' | tail -1)"
  done
  if [[ $ok != 1 ]]; then
    printf 'giving up on chunk %#08x; re-run to resume, or try a lower baud rate\n' "$off"
    exit 1
  fi
  printf 'chunk %#08x ok (try %d)\n' "$off" "$try"
done

cat "$WORK"/*.bin >"$OUT"
echo "joined $(wc -c <"$OUT" | tr -d ' ') bytes into $OUT"

echo "verifying the image against the chip..."
if "$ESPTOOL" --chip esp32 -p "$PORT" -b "$BAUD" verify-flash 0 "$OUT" 2>&1 | tr '\r' '\n' | grep -q "digest matched"; then
  echo "verification successful"
  rm -rf "$WORK"
  sha256 "$OUT" | tee "$OUT.sha256"
else
  echo "VERIFICATION FAILED: do not rely on $OUT"
  exit 1
fi
