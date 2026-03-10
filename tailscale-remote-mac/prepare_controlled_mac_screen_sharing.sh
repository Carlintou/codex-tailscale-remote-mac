#!/bin/bash
set -euo pipefail

REMOTE_USER="${REMOTE_USER:-${SUDO_USER:-$USER}}"

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*"
}

warn() {
  printf 'WARN: %s\n' "$*" >&2
}

kickstart="/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart"

if [[ ! -x "$kickstart" ]]; then
  printf 'ERROR: kickstart not found at %s\n' "$kickstart" >&2
  exit 1
fi

log "Activating Apple Remote Desktop agent for user ${REMOTE_USER}"
sudo "$kickstart" -activate -configure -access -on -users "$REMOTE_USER" -privs -all -restart -agent -menu

log "Ensuring Screen Sharing launch daemon is loaded"
sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.screensharing.plist >/dev/null 2>&1 || true

if sudo lsof -nP -iTCP:5900 -sTCP:LISTEN >/dev/null 2>&1; then
  log "Port 5900 is already listening"
else
  warn "Port 5900 is not listening yet"
fi

cat <<EOF

Manual confirmation still required on the controlled Mac:
  1. Open System Settings > General > Sharing.
  2. Turn on "Remote Management" or "Screen Sharing".
  3. Set "Allow access for" to include user: ${REMOTE_USER}
  4. If you need generic VNC clients, enable "VNC viewers may control screen with password".

Apple's current behavior:
  On macOS 12.1 and later, kickstart cannot fully enable controllable Screen Sharing by itself.
EOF
