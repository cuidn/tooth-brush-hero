# Security Policy

## Supported versions

The project is pre-1.0. Only the latest commit on `main` and the most recent release receive
security fixes.

## Reporting a vulnerability

Please report vulnerabilities **privately** through GitHub:
[Report a vulnerability](https://github.com/cuidn/tooth-brush-hero/security/advisories/new)
(Security tab → "Report a vulnerability").

- Do **not** open a public issue, pull request or discussion for a vulnerability.
- Do **not** post secrets, tokens, signing material, Apple Team IDs or personal data in any public
  place. If you found a leaked secret, report it privately as above so it can be rotated.
- Include the affected version or commit, steps to reproduce, and the expected impact.

You can expect an acknowledgement within 7 days. This is a volunteer project, so fix times vary;
you will be kept informed and credited in the advisory if you wish.

## Scope and data handling

The app works offline, has no accounts, and does not collect or transmit personal data
(see [docs/privacy.md](docs/privacy.md)). Relevant reports include the parent gate bypass, data
leaving the device, and vulnerabilities in the build/CI pipeline or its dependencies.
