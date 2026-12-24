# Security policy

Report security defects privately to the Salvium maintainers before public
disclosure. Do not include credentials, wallet seeds or private keys in issues.

Public download links use an explicit operator-approved version/hash/size
manifest. Changes from GitHub require review and enrollment. This is a pinning
policy, not a claim that binaries have independent release signatures; a trusted
release signer must be provisioned separately for that claim.

Run `npm run test:security` and `npm audit --omit=dev`, then build the entire site
before publishing changes.
