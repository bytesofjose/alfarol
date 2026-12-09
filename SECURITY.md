# Security policy

## Supported versions

Latest `main` only. Alfarol is pre-1.0; no backports.

## Reporting a vulnerability

Open a **private** report via GitHub private vulnerability reporting.
Do not file public issues for credentials, auth bypass, or data leaks.

Include: affected commit, repro steps against a local test server,
impact (what an attacker reads or writes).

## Secrets

Never commit passwords, tokens, cookies, or server URLs pointing at
private hosts. Session data lives in the OS credential path
(`shared_preferences`, opt-in), never in the repo.
