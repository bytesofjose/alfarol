# Contributing to Alfarol

## Scope

Linux desktop Flutter app against Subsonic API servers.
Keep it xplatform: no OS services, no third-party integrations
without maintainer approval.

## Workflow

- One idea per issue, issues carry the `why`.
- New user-facing items get an index number (`#`) at intake.
- Small commits, one verifiable change each.
- `flutter analyze` clean before every push.

## Checks before push

- `flutter analyze` passes.
- Release build succeeds (`flutter build linux --release`).
- No secrets, no LAN IPs, no absolute local paths in code or docs.
- gitleaks clean.

## What not to commit

- `build/`, `.dart_tool/`, `.env`, logs, credentials.
- Binary assets (mascot stays code-drawn).
- Screenshots with personal data.

## Tests

No automated suite yet. Manual verification: launch via `./run.sh`,
confirm window title tag matches `About`, exercise changed flow,
report window width with layout verdicts.
