# Alfarol

Linux desktop music player for Navidrome / Subsonic servers, built with
Flutter. Husky mascot drawn in code (`lib/widgets/husky_mascot.dart`),
no binary assets.

## Features

- Subsonic token auth, persistent session (opt-in).
- Browse albums, artists, songs, playlists, radio, folders.
- Stream playback via `media_kit` (mpv).
- Favorites, search, synced lyrics, queue, shuffle, volume, scrobble.
- Offline downloads, local libraries, multiple servers.
- 25 themes, configurable tables, MPRIS integration.

## Requirements

- Flutter stable (Linux desktop enabled).
- `clang++` for Linux builds.
- A Navidrome or Subsonic server (self-hosted or remote).

## Quickstart

```sh
flutter pub get
flutter run -d linux
```

Release bundle:

```sh
flutter build linux --release
./run.sh
```

`run.sh` launches the local release bundle and clears stale instances.

## Configuration

On first launch the app asks for server URL, username and password.
No defaults point at any server. Session persists only when
"Keep me logged in" is checked.

## Project layout

- `lib/api/` — Subsonic client.
- `lib/player/` — playback controller.
- `lib/ui/` — tabs, collections, cinema, player bar.
- `lib/widgets/husky_mascot.dart` — mascot, drawn in code.
- `docs/` — build history per feedback round.

## Status

Active development. See open issues for pending work.

## Contributing

See `CONTRIBUTING.md`. Issues follow the templates in
`.github/ISSUE_TEMPLATE/`.

## License

MIT — see `LICENSE`.
