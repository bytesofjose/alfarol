#!/bin/sh
export LD_LIBRARY_PATH="$HOME/apps/archroot/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec /path/to/alfarol/build/linux/x64/release/bundle/alfarol "$@"
