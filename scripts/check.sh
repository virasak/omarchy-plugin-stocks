#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir)
      OUT_DIR="${2:?--out-dir requires a directory}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--out-dir <dir>]" >&2
      exit 2
      ;;
  esac
done

TMP_DIR=""
if [[ -z "$OUT_DIR" ]]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  OUT_DIR="$TMP_DIR"
else
  mkdir -p "$OUT_DIR"
fi

cd "$ROOT_DIR"

echo "[1/4] Running node test.js..."
node test.js

echo "[2/4] Running omarchy plugin validate..."
omarchy plugin validate .

echo "[3/4] Running qmllint..."
QMLLINT_BIN="/usr/lib/qt6/bin/qmllint"
if [[ ! -x "$QMLLINT_BIN" ]]; then
  QMLLINT_BIN="$(command -v qmllint || command -v qmllint-qt6 || true)"
fi
if [[ -z "$QMLLINT_BIN" ]]; then
  echo "qmllint not found" >&2
  exit 1
fi

set +e
QMLLINT_RAW="$("$QMLLINT_BIN" -I /usr/share/omarchy/shell ./*.qml 2>&1)"
set -e

QMLLINT_REAL="$(printf '%s\n' "$QMLLINT_RAW" \
  | grep -E '^(Error:|Warning:)' \
  | grep -vE '\[import\]|\[unqualified\]|\[missing-property\]|\[unresolved-type\]|\[type-instantiated-recursively\]' \
  | grep -vE '^Warning: BarWidget\.qml:[0-9]+:[0-9]+: BarWidget is part of an inheritance cycle: BarWidget -> BarWidget \[inheritance-cycle\]$' \
  | grep -vE '^Warning: BarWidget\.qml:[0-9]+:[0-9]+: Component is missing required property modelData from BorderSurface \[required\]$' \
  || true)"

if [[ -n "$QMLLINT_REAL" ]]; then
  echo "qmllint found real issues:" >&2
  printf '%s\n' "$QMLLINT_REAL" >&2
  exit 1
fi
echo "qmllint clean (0 real errors/warnings)."

echo "[4/4] Running omarchy agent look plugin states..."
STATES=(
  "default|"
  "demo_up|--set demoSymbol=NVDA --set demoPrice=138.45 --set demoChangePercent=2.34"
  "demo_down|--set demoSymbol=TSLA --set demoPrice=391.54 --set demoChangePercent=-1.82"
  "compact|--set demoSymbol=^GSPC --set demoPrice=6012.50 --set demoChangePercent=0.45 --set barMode=compact"
  "price|--set demoSymbol=AAPL --set demoPrice=245.10 --set demoChangePercent=0.88 --set barMode=price"
)

for entry in "${STATES[@]}"; do
  name="${entry%%|*}"
  args="${entry#*|}"
  out_file="$OUT_DIR/${name}.png"
  # shellcheck disable=SC2086
  output="$(omarchy agent look plugin . $args --out "$out_file" 2>&1)"
  printf '  %s: %s\n' "$name" "$(printf '%s\n' "$output" | tr '\n' ' ')"
  if printf '%s\n' "$output" | grep -qE "problems:|The widget didn't render\."; then
    echo "look check failed for state '$name'" >&2
    exit 1
  fi
done

echo "All checks passed."
