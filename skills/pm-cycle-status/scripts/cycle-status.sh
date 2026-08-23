#!/usr/bin/env bash
# cycle-status.sh — report the newest artifact in each .nxf cycle folder.
#
# The filenames in these folders mix local time and UTC and some carry no time
# at all, so the filesystem timestamp is the authority here: creation (birth)
# time where the platform records it, mtime otherwise.
#
# Usage:  cycle-status.sh [project-root]      (default: current directory)
#
# Output: tab-separated, one line per folder, columns:
#   folder  epoch  local-time  time-source  filename  count
# Empty or missing folders report "-" for every field but count (0).
# A leading "now" line gives the current local time and zone for reference.

set -uo pipefail

root="${1:-.}"
nxf="$root/.nxf"

# --- platform shims -------------------------------------------------------
if stat -f '%m' . >/dev/null 2>&1; then
  file_times() { stat -f '%B %m' "$1"; }   # BSD/macOS: birth mtime
else
  file_times() { stat -c '%W %Y' "$1"; }   # GNU: birth (0 = unrecorded) mtime
fi

if date -r 0 '+%s' >/dev/null 2>&1; then
  fmt() { date -r "$1" '+%Y-%m-%d %H:%M'; }
else
  fmt() { date -d "@$1" '+%Y-%m-%d %H:%M'; }
fi

printf 'now\t%s\t%s\t%s\t-\t-\n' "$(date '+%s')" "$(date '+%Y-%m-%d %H:%M')" "$(date '+%Z')"

if [ ! -d "$nxf" ]; then
  printf 'nxf\t-\t-\tmissing\t%s\t0\n' "$nxf"
  exit 0
fi

for folder in next-task review session-report; do
  dir="$nxf/$folder"
  best_epoch=""; best_file=""; best_src=""; count=0

  if [ -d "$dir" ]; then
    for f in "$dir"/*.md; do
      [ -f "$f" ] || continue
      count=$((count + 1))
      times=$(file_times "$f")
      birth=${times%% *}
      mtime=${times##* }
      if [ "${birth:-0}" -gt 0 ] 2>/dev/null; then
        epoch=$birth; src=birth
      else
        epoch=$mtime; src=mtime
      fi
      if [ -z "$best_epoch" ] || [ "$epoch" -gt "$best_epoch" ]; then
        best_epoch=$epoch; best_file=$(basename "$f"); best_src=$src
      fi
    done
  fi

  if [ -n "$best_epoch" ]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$folder" "$best_epoch" "$(fmt "$best_epoch")" "$best_src" "$best_file" "$count"
  else
    printf '%s\t-\t-\t-\t-\t%s\n' "$folder" "$count"
  fi
done
