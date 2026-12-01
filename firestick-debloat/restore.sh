#!/usr/bin/env bash
# Undo debloat.sh.
#
#   ./restore.sh                     # undo the most recent --apply run
#   ./restore.sh backups/run-XXXX    # undo a specific run
#   ./restore.sh --baseline backups/baseline-XXXX
#                                    # safety net: re-enable EVERY package that was enabled in that
#                                    # baseline but is disabled now (whatever disabled it)
#   ./restore.sh --dry-run ...       # preview only
#
# Each package/setting is logged to <run>/restore-<timestamp>/touched-*.tsv before it is changed.
source "$(dirname "$0")/lib.sh"

DRY=0; MODE=run; SRC=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)  DRY=1 ;;
    --baseline) MODE=baseline; shift; SRC="${1:-}" ;;
    -h|--help)  sed -n '2,11p' "$0"; exit 0 ;;
    *)          SRC="$1" ;;
  esac
  shift
done
[[ -n "$SRC" ]] || SRC="$(latest_run)"
[[ -d "$SRC" ]] || die "not a directory: $SRC"

require_device

WORK="$(mktemp -d "${TMPDIR:-/tmp}/firetv-restore.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
snapshot_packages "$WORK/now"

# Packages to re-enable.
if [[ $MODE == run ]]; then
  [[ -f "$SRC/touched-packages.tsv" ]] || die "$SRC has no touched-packages.tsv"
  awk -F'\t' 'NR>1 && $2=="enabled" {print $1}' "$SRC/touched-packages.tsv" > "$WORK/targets"
else
  [[ -f "$SRC/enabled.txt" ]] || die "$SRC is not a baseline dir (no enabled.txt)"
  comm -12 "$SRC/enabled.txt" "$WORK/now/disabled.txt" > "$WORK/targets"   # enabled then, disabled now
fi
if [[ $MODE == run && -f "$SRC/touched-settings.tsv" ]]; then
  tail -n +2 "$SRC/touched-settings.tsv" > "$WORK/settings"
else
  : > "$WORK/settings"      # baseline mode restores packages only; restoring every setting is too blunt
fi

OUT="$SRC/restore-$(ts)"
if [[ $DRY -eq 0 ]]; then
  mkdir -p "$OUT"
  printf 'package\tstate_before_restore\n'                     > "$OUT/touched-packages.tsv"
  printf 'namespace\tkey\tvalue_before_restore\trestored_to\n' > "$OUT/touched-settings.tsv"
fi

main() {
  local n=0 pkg st out ns key prev new cur
  if [[ $DRY -eq 1 ]]; then log "DRY RUN: restoring from $SRC"; else log "Restoring from $SRC  (log: $OUT)"; fi

  while IFS= read -r pkg; do
    [[ -n "$pkg" ]] || continue
    st="$(state_in "$pkg" "$WORK/now")"
    if [[ "$st" != disabled ]]; then log "  skip     $pkg ($st)"; continue; fi
    if [[ $DRY -eq 1 ]]; then log "  would enable $pkg"; n=$((n+1)); continue; fi
    printf '%s\t%s\n' "$pkg" "$st" >> "$OUT/touched-packages.tsv"   # record BEFORE changing
    out="$(ash pm enable --user 0 "$pkg" 2>&1 || true)"
    log "  enable   $pkg  -> $out"; n=$((n+1))
  done < "$WORK/targets"

  while IFS=$'\t' read -r ns key prev new; do
    [[ -n "$ns" ]] || continue
    cur="$(ash settings get "$ns" "$key")"
    if [[ $DRY -eq 1 ]]; then log "  would restore $ns $key: $cur -> $prev"; continue; fi
    printf '%s\t%s\t%s\t%s\n' "$ns" "$key" "$cur" "$prev" >> "$OUT/touched-settings.tsv"
    if [[ "$prev" == "null" || -z "$prev" ]]; then
      ash settings delete "$ns" "$key" >/dev/null; log "  deleted  $ns $key (did not exist before)"
    else
      ash settings put "$ns" "$key" "$prev";        log "  restored $ns $key = $prev"
    fi
  done < "$WORK/settings"

  if [[ $DRY -eq 1 ]]; then log "Preview: $n package(s) would be re-enabled."
  else log "Done: $n package(s) re-enabled. Reboot recommended: adb reboot"; fi
}

if [[ $DRY -eq 1 ]]; then main; else main 2>&1 | tee -a "$OUT/restore.log"; fi
