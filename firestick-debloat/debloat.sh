#!/usr/bin/env bash
# Disable Fire TV bloat with `pm disable-user --user 0` (reversible) and apply speed/privacy settings.
#
# DRY RUN BY DEFAULT. Nothing on the device changes unless you pass --apply.
#
#   ./debloat.sh                          # preview tier "safe" + settings
#   ./debloat.sh --tier safe --apply      # do it
#   ./debloat.sh --tier safe --tier moderate --apply
#   ./debloat.sh --tier alexa --apply     # opt-in tiers: alexa, ota
#   ./debloat.sh --no-settings ...        # packages only
#   ./debloat.sh --list my-extra.txt ...  # any extra list file in the same format
#
# Before each change, the package's previous state (or the setting's previous value) is appended
# to backups/run-<timestamp>/touched-*.tsv, so restore.sh can undo exactly what was done.
source "$(dirname "$0")/lib.sh"

APPLY=0; DO_SETTINGS=1; FILES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply)       APPLY=1 ;;
    --no-settings) DO_SETTINGS=0 ;;
    --tier)        shift
                   case "${1:-}" in safe|moderate|alexa|ota) FILES+=("$LISTS/$1.txt") ;;
                     *) die "unknown tier '${1:-}' (safe | moderate | alexa | ota)" ;; esac ;;
    --list)        shift; [[ -f "${1:-}" ]] || die "list file not found: ${1:-}"; FILES+=("$1") ;;
    -h|--help)     sed -n '2,14p' "$0"; exit 0 ;;
    *)             die "unknown option: $1 (see --help)" ;;
  esac
  shift
done
[[ ${#FILES[@]} -gt 0 ]] || FILES=("$LISTS/safe.txt")

require_device

WORK="$(mktemp -d "${TMPDIR:-/tmp}/firetv-debloat.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

if [[ $APPLY -eq 1 ]]; then
  RUN="$BACKUP_ROOT/run-$(ts)"
  mkdir -p "$RUN"
  log "Taking baseline first ..."
  bash "$HERE/baseline.sh" "$RUN/baseline" > "$RUN/baseline.log" 2>&1 || die "baseline failed, see $RUN/baseline.log"
  SNAP="$RUN/baseline"
  TOUCHED_PKGS="$RUN/touched-packages.tsv"
  TOUCHED_SET="$RUN/touched-settings.tsv"
  printf 'package\tprevious_state\n'       > "$TOUCHED_PKGS"
  printf 'namespace\tkey\tprevious\tnew\n' > "$TOUCHED_SET"
  echo "$RUN" > "$BACKUP_ROOT/latest-run.txt"
  for f in "${FILES[@]}" "$LISTS/settings.txt"; do cp "$f" "$RUN/"; done   # record exactly what ran
else
  SNAP="$WORK/snap"
  snapshot_packages "$SNAP"
fi

main() {
  local n_dis=0 n_skip=0 n_fail=0 n_guard=0 seen=" " f pkg st out ns key val old
  if [[ $APPLY -eq 1 ]]; then log "LIVE RUN. Backup + log: $RUN"
  else log "DRY RUN: nothing will change. Re-run with --apply to do it."; fi

  for f in "${FILES[@]}"; do
    echo; log "== $(basename "$f")"
    read_list "$f" > "$WORK/pkgs"
    while IFS= read -r pkg; do
      [[ "$seen" == *" $pkg "* ]] && continue; seen="$seen$pkg "
      if is_protected "$pkg"; then
        log "  GUARD    $pkg  (in do-not-touch.txt, refusing)"; n_guard=$((n_guard+1)); continue
      fi
      st="$(state_in "$pkg" "$SNAP")"
      case "$st" in
        missing)  log "  skip     $pkg  (not installed)";    n_skip=$((n_skip+1)); continue ;;
        disabled) log "  skip     $pkg  (already disabled)"; n_skip=$((n_skip+1)); continue ;;
      esac
      if [[ $APPLY -eq 0 ]]; then log "  would disable  $pkg"; n_dis=$((n_dis+1)); continue; fi
      printf '%s\t%s\n' "$pkg" "$st" >> "$TOUCHED_PKGS"            # record BEFORE changing
      out="$(ash pm disable-user --user 0 "$pkg" 2>&1 || true)"
      if [[ "$out" == *"new state: disabled"* ]]; then
        log "  disabled $pkg"; n_dis=$((n_dis+1))
      else
        log "  FAILED   $pkg  -> $out"; n_fail=$((n_fail+1))       # e.g. "Cannot disable a protected package"
      fi
    done < "$WORK/pkgs"
  done

  if [[ $DO_SETTINGS -eq 1 ]]; then
    echo; log "== settings (speed + privacy)"
    sed -e 's/#.*//' "$LISTS/settings.txt" | awk 'NF==3' > "$WORK/settings"
    while read -r ns key val; do
      old="$(ash settings get "$ns" "$key")"
      if [[ "$old" == "$val" ]]; then log "  ok       $ns $key = $val"; continue; fi
      if [[ $APPLY -eq 0 ]]; then log "  would set $ns $key: $old -> $val"; continue; fi
      printf '%s\t%s\t%s\t%s\n' "$ns" "$key" "$old" "$val" >> "$TOUCHED_SET"   # record BEFORE changing
      ash settings put "$ns" "$key" "$val"
      log "  set      $ns $key: $old -> $val"
    done < "$WORK/settings"
  fi

  echo
  if [[ $APPLY -eq 1 ]]; then
    log "Done: $n_dis disabled, $n_skip skipped, $n_fail failed, $n_guard refused by guard."
    log "Undo everything from this run:  ./restore.sh $RUN"
    log "Reboot recommended:  adb reboot"
  else
    log "Preview: $n_dis would be disabled, $n_skip skipped, $n_guard refused by guard."
  fi
}

if [[ $APPLY -eq 1 ]]; then main 2>&1 | tee -a "$RUN/debloat.log"; else main; fi
