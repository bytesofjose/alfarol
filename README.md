# Alfarol

Personal Navidrome/Subsonic music player for Linux desktop, built with
Flutter. Pet/mascot: husky face (`lib/widgets/husky_mascot.dart`, drawn in
code, no assets).

## Scope v0.1

- Connect to Navidrome via Subsonic API (token auth, `ping.view`).
- Browse recent albums, artists, songs, playlists, radio, folders.
- Stream playback (`getAlbum` + `stream` via media_kit/mpv).
- Favorites, search, lyrics, queue, shuffle, volume, scrobble.
- Optional persistent session ("Keep me logged in").

## Toolchain (rootless)

```sh
export PATH="$HOME/apps/flutter/bin:$HOME/.local/bin:$PATH"
export LD_LIBRARY_PATH="$HOME/apps/archroot/usr/lib"
flutter pub get && flutter run -d linux
```

clang++ comes from Arch `clang`/`clang-libs`/`llvm-libs` packages extracted
rootless to `~/apps/archroot` (no sudo).

## Status

- Window live on ws1; server probe OK (ping/albums/stream).
