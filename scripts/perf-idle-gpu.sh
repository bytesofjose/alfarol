#!/bin/sh
# Standardized idle-GPU sampler for alfarol (supports the GH #9 close report).
# Measures the app's own SM utilization while it sits in a fixed playback state.
#
# Usage: perf-idle-gpu.sh <paused|playing> [seconds=60] [mpris-name=alfarol]
#
# Protocol: set MPRIS state via playerctl, settle 5s, sample `nvidia-smi pmon`
# once per second, report per-process SM% (samples, nonzero, median, p95, max)
# plus device utilization before/after as context. `-` samples count as 0.
set -eu

STATE="${1:?usage: perf-idle-gpu.sh <paused|playing> [seconds] [mpris-name]}"
SECS="${2:-60}"
PLAYER="${3:-alfarol}"
OUT="${OUT:-/tmp/opencode/alfarol-perf}"

mkdir -p "$OUT"
STAMP="$(date +%Y%m%d-%H%M%S)"
RAW="$OUT/pmon-$STATE-$STAMP.log"

command -v playerctl >/dev/null || { echo "playerctl missing"; exit 2; }
command -v nvidia-smi >/dev/null || { echo "nvidia-smi missing"; exit 2; }
command -v python3 >/dev/null || { echo "python3 missing"; exit 2; }

PID="$(pgrep -x "$PLAYER" | head -n 1)"
[ -n "$PID" ] || { echo "$PLAYER not running"; exit 2; }

if [ "$STATE" = "paused" ]; then
  playerctl -p "$PLAYER" pause
else
  playerctl -p "$PLAYER" play
fi
sleep 5
STATE_BEFORE="$(playerctl -p "$PLAYER" status 2>/dev/null || echo unknown)"
ACTUAL="$STATE_BEFORE"
DEV_BEFORE="$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits)"

nvidia-smi pmon -c "$SECS" > "$RAW" 2>/dev/null || true

DEV_AFTER="$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits)"
STATE_AFTER="$(playerctl -p "$PLAYER" status 2>/dev/null || echo unknown)"

python3 - "$RAW" "$PID" <<'EOF'
import statistics, sys
raw, pid = sys.argv[1], sys.argv[2]
vals = []
for line in open(raw, errors='replace'):
    p = line.split()
    if len(p) >= 10 and p[1] == pid and p[-1].startswith('alfarol'):
        v = p[3]
        vals.append(0 if v == '-' else int(v))
nz = [v for v in vals if v > 0]
print(f"samples={len(vals)} nonzero={len(nz)}")
if vals:
    print(f"median={statistics.median(vals)} "
          f"p95={sorted(vals)[max(0, int(len(vals)*0.95)-1)]} "
          f"max={max(vals)}")
EOF
echo "mpris-state=$ACTUAL device-util-before=${DEV_BEFORE}% device-util-after=${DEV_AFTER}%"
echo "state-before=$STATE_BEFORE state-after=$STATE_AFTER"
if [ "$STATE" = "paused" ]; then WANT="Paused"; else WANT="Playing"; fi
if [ "$STATE_BEFORE" != "$WANT" ] || [ "$STATE_AFTER" != "$WANT" ]; then
  echo "INVALID: playback state changed during sampling (wanted $WANT)"
  exit 3
fi
echo "raw=$RAW"
