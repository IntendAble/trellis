# Security policy

## Supported versions

Security fixes target the latest release (0.1.0 and later). Trellis is distributed as source and as ad-hoc signed, non-notarized disk images on the [Releases](https://github.com/IntendAble/trellis/releases) page, built by GitHub Actions from a tagged commit; each has a SHA-256 checksum.

## Reporting a vulnerability

Please do not open a public issue for security problems. Use GitHub's
[private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability)
on this repository ("Security" tab → "Report a vulnerability").

Include the Trellis version or commit, your macOS version, steps to reproduce, and the impact you observed. You should get an acknowledgement within 7 days.

The security model — what Trellis stores, where, and what it does not protect against — is described in [docs/SECURITY.md](docs/SECURITY.md).
