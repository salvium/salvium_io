# Changelog

## 0.1.0 — 2026-12-22

- Keep the removed root bootstrap absent; install administrative controls only
  from a root-owned, reviewed bundle, without copying root SSH keys.
- Snapshot untrusted static content safely before publication. Reject symlinks,
  hard links, special files, sensitive names, oversized trees and unstable files.
  Serialize both website and documentation publication and keep releases root-owned.
- Pin approved wallet download URLs, versions, exact hashes and sizes independently
  of live GitHub metadata. Require explicit enrollment for updates. Independent
  release-signature verification awaits the operator's trusted signing identity.
- Update the vulnerable HTML/SVG dependency chain to patched compatible versions.
  Add deployment-boundary and release-policy regressions.
