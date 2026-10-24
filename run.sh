#!/bin/sh
DIR="$(cd "$(dirname "$0")" && pwd)"
export LD_LIBRARY_PATH="$HOME/apps/archroot/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export XCURSOR_THEME="${XCURSOR_THEME:-Adwaita}"
export XCURSOR_SIZE="${XCURSOR_SIZE:-24}"
pkill -x alfarol 2>/dev/null
pkill -x alfarol 2>/dev/null
sleep 0.3
echo "Launching Alfarol (bundle built: $(date -r "$DIR/build/linux/x64/release/bundle/lib/libapp.so" '+%F %T'))"
exec "$DIR/build/linux/x64/release/bundle/alfarol" "$@"
