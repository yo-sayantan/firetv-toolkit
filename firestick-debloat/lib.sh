#!/usr/bin/env bash
# Shared helpers, sourced by baseline.sh / debloat.sh / restore.sh.
# Written for macOS's stock bash 3.2 (no mapfile, no associative arrays).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LISTS="$HERE/lists"
BACKUP_ROOT="$HERE/backups"

# If more than one device is connected, pick one: FIRETV=192.168.29.50:5555 ./debloat.sh
# adb not on PATH? point at it: ADB_BIN=~/Library/Android/sdk/platform-tools/adb ./debloat.sh
ADB_BIN="${ADB_BIN:-adb}"
if [[ -n "${FIRETV:-}" ]]; then ADB=("$ADB_BIN" -s "$FIRETV"); else ADB=("$ADB_BIN"); fi

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "[$(date +%H:%M:%S)] $*"; }
ts()  { date +%Y%m%d-%H%M%S; }

# Run a command on the device and strip the CR that adb adds to every line.
ash() { "${ADB[@]}" shell "$@" </dev/null | tr -d '\r'; }

require_device() {
  command -v "$ADB_BIN" >/dev/null 2>&1 || die "adb not found. Install it: brew install android-platform-tools"
  local state
  state="$("${ADB[@]}" get-state 2>/dev/null || true)"
  [[ "$state" == "device" ]] || die "No authorized device. Run 'adb connect <stick-ip>:5555', accept the prompt on the TV, then retry. (Several devices? set FIRETV=<ip>:5555)"
}

# Print package names from a list file: drop comments, blank lines and inline '# notes'.
read_list() { sed -e 's/#.*//' "$1" | awk 'NF {print $1}'; }

# Do-not-touch patterns, loaded once. (No process substitution anywhere: some sandboxes and
# restricted shells have no /dev/fd.)
PROTECTED_PATTERNS="$(read_list "$LISTS/do-not-touch.txt")"

# True if the package matches a do-not-touch pattern (trailing * allowed).
is_protected() {
  local pkg="$1" pat hit=1 IFS=$'\n'
  set -f                                   # don't let * expand against local files
  for pat in $PROTECTED_PATTERNS; do
    # shellcheck disable=SC2053            # unquoted on purpose: $pat may be a glob
    if [[ "$pkg" == $pat ]]; then hit=0; break; fi
  done
  set +f
  return $hit
}

# Snapshot package states into a directory: all.txt / enabled.txt / disabled.txt (one name per line).
snapshot_packages() {
  local dir="$1"
  mkdir -p "$dir"
  ash pm list packages    | sed 's/^package://' | sort > "$dir/all.txt"
  ash pm list packages -e | sed 's/^package://' | sort > "$dir/enabled.txt"
  ash pm list packages -d | sed 's/^package://' | sort > "$dir/disabled.txt"
}

# State of one package against a snapshot dir: missing | enabled | disabled
state_in() {
  local pkg="$1" dir="$2"
  if ! grep -qxF "$pkg" "$dir/all.txt"; then echo missing
  elif grep -qxF "$pkg" "$dir/disabled.txt"; then echo disabled
  else echo enabled; fi
}

latest_run() {
  [[ -f "$BACKUP_ROOT/latest-run.txt" ]] || die "No previous debloat run found in $BACKUP_ROOT"
  cat "$BACKUP_ROOT/latest-run.txt"
}
