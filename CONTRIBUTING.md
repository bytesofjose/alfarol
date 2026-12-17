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

Automated unit tests live in `test/` (pure logic only: auth token, queue
index math, table config, marquee slice, animation gates).

- Run locally: `flutter test`
- `flutter analyze` and `flutter test` gate every change in CI; the
  homelab deploy runs only after the test job passes.
- Nightly: `.github/workflows/nightly.yml` (GitHub Actions) runs daily at
  03:17 UTC on `main` — analyze + test + Linux release build — and uploads
  a dated artifact (14-day retention). Failures maintain a rolling
  `Nightly build failing` issue, closed by the next green run; trigger it
  on demand with workflow dispatch. Nightly builds never deploy.
- No golden/UI tests and no tests against a live server yet.
- Manual verification still applies for UI changes: launch via `./run.sh`,
  confirm window title tag matches `About`, exercise changed flow,
  report window width with layout verdicts.
