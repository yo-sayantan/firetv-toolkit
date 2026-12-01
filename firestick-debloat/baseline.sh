#!/usr/bin/env bash
# Read-only snapshot of the stick: enabled/disabled/all packages, every setting, model and Fire OS
# version. Changes nothing on the device. debloat.sh also runs this automatically before --apply.
#
#   ./baseline.sh            -> backups/baseline-<timestamp>/
#   ./baseline.sh <dir>      -> <dir>/
source "$(dirname "$0")/lib.sh"
require_device

dir="${1:-$BACKUP_ROOT/baseline-$(ts)}"
mkdir -p "$dir"

snapshot_packages "$dir"
cp "$dir/enabled.txt" "$dir/pm-list-packages-e.txt"   # the literal `pm list packages -e` baseline
for ns in global secure system; do
  ash settings list "$ns" > "$dir/settings-$ns.txt"
done
ash settings get secure enabled_accessibility_services > "$dir/accessibility-services.txt"

{
  echo "model=$(ash getprop ro.product.model)"
  echo "device=$(ash getprop ro.product.device)"
  echo "fireos=$(ash getprop ro.build.version.name)"
  echo "fireos_num=$(ash getprop ro.build.version.number)"
  echo "android=$(ash getprop ro.build.version.release)"
  echo "sdk=$(ash getprop ro.build.version.sdk)"
  echo "taken_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$dir/device.txt"

log "Baseline saved to $dir"
cat "$dir/device.txt"
echo "packages: $(wc -l < "$dir/all.txt" | tr -d ' ') total, $(wc -l < "$dir/enabled.txt" | tr -d ' ') enabled, $(wc -l < "$dir/disabled.txt" | tr -d ' ') disabled"
