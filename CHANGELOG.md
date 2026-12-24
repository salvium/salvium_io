# Changelog

## 2026-12-24

- Remove environment-specific operations files and infrastructure references
  from the public source tree. Retain the generic file-validation regression tests.

## 0.1.0 — 2026-12-22

- Validate static content before publication, including links, special files,
  sensitive names, oversized trees and unstable files.
- Pin approved wallet download URLs, versions, exact hashes and sizes independently
  of live GitHub metadata. Require explicit enrollment for updates. Independent
  release-signature verification awaits the operator's trusted signing identity.
- Update the vulnerable HTML/SVG dependency chain to patched compatible versions.
  Add file-validation and release-policy regressions.
