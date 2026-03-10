#!/bin/bash
set -euo pipefail

ROLE="${ROLE:-controller}"
TAILSCALE_HOSTNAME="${TAILSCALE_HOSTNAME:-$(scutil --get LocalHostName 2>/dev/null || hostname -s)}"
ACCEPT_DNS="${ACCEPT_DNS:-true}"
ACCEPT_ROUTES="${ACCEPT_ROUTES:-false}"
TAILSCALE_APP="/Applications/Tailscale.app"
TAILSCALE_CLI=""

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*"
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

require_macos_12_or_newer() {
  local major minor
  major="$(sw_vers -productVersion | awk -F. '{print $1}')"
  minor="$(sw_vers -productVersion | awk -F. '{print $2}')"
  if [[ "$major" -lt 12 ]]; then
    die "macOS 12 Monterey or newer is required"
  fi
  if [[ "$major" -eq 12 && "$minor" -lt 0 ]]; then
    die "macOS 12 Monterey or newer is required"
  fi
}

fetch_latest_pkg_url() {
  curl -fsSL "https://pkgs.tailscale.com/stable/" \
    | perl -ne 'print "https://pkgs.tailscale.com/stable/$1\n" if /href="(Tailscale-[0-9.]+-macos\.pkg)"/' \
    | head -n1
}

install_tailscale() {
  local pkg_url pkg_file
  pkg_url="$(fetch_latest_pkg_url)"
  [[ -n "$pkg_url" ]] || die "failed to resolve the latest Tailscale macOS package URL"

  pkg_file="$(mktemp /tmp/tailscale-macos-XXXXXX.pkg)"
  trap 'rm -f "$pkg_file"' EXIT

  log "Downloading ${pkg_url}"
  curl -fL "$pkg_url" -o "$pkg_file"

  log "Installing Tailscale"
  sudo installer -pkg "$pkg_file" -target /
}

resolve_tailscale_cli() {
  if [[ -x "${TAILSCALE_APP}/Contents/MacOS/Tailscale" ]]; then
    TAILSCALE_CLI="${TAILSCALE_APP}/Contents/MacOS/Tailscale"
    return
  fi
  if command -v tailscale >/dev/null 2>&1; then
    TAILSCALE_CLI="$(command -v tailscale)"
    return
  fi
  die "unable to locate the Tailscale CLI"
}

start_tailscale_app() {
  log "Starting Tailscale.app"
  open -ga "$TAILSCALE_APP"
  sleep 5
}

prompt_for_auth_key() {
  if [[ -n "${TS_AUTH_KEY:-}" ]]; then
    return
  fi

  printf 'Paste the Tailscale auth key for this Mac, then press Enter: ' >&2
  IFS= read -r -s TS_AUTH_KEY
  printf '\n' >&2
  export TS_AUTH_KEY
}

join_tailnet() {
  local -a args
  args=(up --reset "--hostname=${TAILSCALE_HOSTNAME}" "--accept-dns=${ACCEPT_DNS}" "--accept-routes=${ACCEPT_ROUTES}" "--auth-key=${TS_AUTH_KEY}")

  if [[ "${ROLE}" != "controlled" && "${ROLE}" != "controller" ]]; then
    die "ROLE must be controller or controlled"
  fi

  log "Joining tailnet as ${ROLE} (${TAILSCALE_HOSTNAME})"
  "${TAILSCALE_CLI}" "${args[@]}"
}

show_status() {
  log "Tailscale status"
  "${TAILSCALE_CLI}" status || true
  log "Tailscale IPs"
  "${TAILSCALE_CLI}" ip -4 || true
}

print_next_steps() {
  cat <<EOF

Completed Tailscale installation and join flow.

Important next step on the controlled Mac:
  1. Open System Settings > General > Sharing.
  2. Turn on "Remote Management" or "Screen Sharing".
  3. Add the macOS user that should be allowed to control this Mac.
  4. If macOS prompts for the Tailscale system extension or VPN profile, approve it.

Why this is still manual:
  Apple documents that on macOS 12.1 and later, Screen Sharing cannot be fully enabled for control through the kickstart CLI alone.
EOF
}

main() {
  need_cmd curl
  need_cmd perl
  need_cmd open
  need_cmd sw_vers
  need_cmd scutil
  need_cmd installer

  require_macos_12_or_newer
  prompt_for_auth_key
  install_tailscale
  resolve_tailscale_cli
  start_tailscale_app
  join_tailnet
  show_status
  print_next_steps
}

main "$@"
