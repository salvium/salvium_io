# Website security controls

The site is static. Its build dependencies do not run as root on VPS1. Root-level
publishers and server configuration come only from an administrator-reviewed,
root-owned bundle, never from the build account or deployment staging.

Public download links use an explicit operator-approved version/hash/size
manifest. Changes from GitHub require review and enrollment. This is a pinning
policy, not a claim that binaries have independent release signatures; a trusted
release signer must be provisioned separately for that claim.

The public-key-only content deployment account can stage site files and invoke
fixed publishers. Those publishers copy bounded, regular-file-only content into
new root-owned snapshots before validation and atomic publication. Their shared
helper rejects links and special files without opening them. Build output cannot
replace administrative programs, Nginx configuration or sudoers rules.

Run `npm run test:security` and `npm audit --omit=dev`, then build the entire site
before deployment. See `deploy/VPS1.md` for the trusted installation boundary.
