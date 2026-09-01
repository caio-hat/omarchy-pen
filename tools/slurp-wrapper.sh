#!/bin/bash
# Omarchy Stylus Bridge Wrapper for Slurp
# Bridges Wacom AES/MPP/EMR stylus contact events to virtual pointer clicks for slurp region selection

REAL_SLURP="/usr/bin/slurp"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Locate pen-slurp-bridge
if [[ -x "$SCRIPT_DIR/pen-slurp-bridge" ]]; then
  BRIDGE_BIN="$SCRIPT_DIR/pen-slurp-bridge"
elif [[ -x "$HOME/.config/omarchy/plugins/caiohat.pen/tools/pen-slurp-bridge" ]]; then
  BRIDGE_BIN="$HOME/.config/omarchy/plugins/caiohat.pen/tools/pen-slurp-bridge"
elif command -v pen-slurp-bridge >/dev/null 2>&1; then
  BRIDGE_BIN="$(command -v pen-slurp-bridge)"
fi

BRIDGE_PID=""

cleanup() {
  if [[ -n "$BRIDGE_PID" ]]; then
    kill -TERM "$BRIDGE_PID" 2>/dev/null
    wait "$BRIDGE_PID" 2>/dev/null
  fi
}

trap cleanup EXIT INT TERM

if [[ -n "$BRIDGE_BIN" && -x "$BRIDGE_BIN" ]]; then
  "$BRIDGE_BIN" >/dev/null 2>&1 &
  BRIDGE_PID=$!
  sleep 0.08
fi

if [[ -x "$REAL_SLURP" ]]; then
  "$REAL_SLURP" "$@"
  EXIT_CODE=$?
else
  echo "Error: /usr/bin/slurp not found" >&2
  EXIT_CODE=1
fi

cleanup
trap - EXIT INT TERM
exit $EXIT_CODE
