#!/bin/bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  cat <<'EOF' >&2
Usage:
  ./connect_to_controlled_mac.sh <tailscale-ip-or-magicdns-name>

Examples:
  ./connect_to_controlled_mac.sh 100.101.102.103
  ./connect_to_controlled_mac.sh mac-studio.ts.net
EOF
  exit 1
fi

TARGET="$1"
TAILSCALE_CLI="/Applications/Tailscale.app/Contents/MacOS/Tailscale"

if [[ -x "$TAILSCALE_CLI" ]]; then
  "$TAILSCALE_CLI" ping --timeout=5s "$TARGET" || true
fi

open "vnc://${TARGET}"
