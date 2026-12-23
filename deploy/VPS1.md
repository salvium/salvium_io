# VPS1 website deployment

VPS1 hosts three independent virtual hosts:

- `www.salvium.network` serves `/var/www/www.salvium.network/current`.
- `salvium.network` redirects to `https://www.salvium.network`.
- `docs.salvium.network` serves `/var/www/docs.salvium.network/current`.
- `explorer.salvium.network` keeps its existing configuration, files, service,
  and certificate. The website installer does not select or modify it.

## DNS required before installation

These names must resolve to VPS1 (`179.66.135.211`) before Certbot runs:

| Type | Name | Target |
|---|---|---|
| A | `@` | `179.66.135.211` |
| A or CNAME | `www` | `179.66.135.211` or `salvium.network` |
| A | `docs` | `179.66.135.211` |

The existing `explorer` record remains unchanged.

## Administrative security controls

The former bootstrap script was removed. Never install root publishers, sudoers
rules, SSH keys or Nginx configuration from `/opt/salvium-web`, the build account,
or a content-deployment staging directory.

Review the administrative changes locally, commit them, then transfer a Git
archive containing `deploy/` and `public/downloads/approved-releases.json` into a
new root-owned directory under `/root` on VPS1. Run
`deploy/install-vps1-controls.sh` there as root. It rejects writable or non-root
administrative sources and installs both static publishers plus their shared
file-copy helper. Ordinary content deployments cannot update these controls.
The installer does not import root's SSH keys, change certificates or alter
Nginx. Register deployment public keys explicitly through the administrator.

Publishers accept no arguments, serialize publication, and create a new root-only
snapshot before inspecting content. Copying rejects links, special files,
sensitive names, changing files and oversized trees. The live release directories
are root-owned. The website's approved download manifest is independently pinned
under `/etc/salvium-web`; a build account cannot change its approved hashes.

## Wallet download approvals

`public/downloads/approved-releases.json` contains the reviewed existing v1.2.0
URLs, exact SHA-256 values and sizes. A live GitHub response cannot approve a
changed binary, URL or digest. A new version requires explicit manifest review
and administrative enrollment. Builds fail if current upstream metadata differs.
Transient network failure can reuse the approved input, never arbitrary generated
output. The policy is covered by `npm run test:security`.

These are operator-pinned hashes, **not an independent release signature**.
A separately trusted release-signing public key and signed checksum manifest
must be provisioned before claiming independent signature authentication. No
new signing identity is silently generated or substituted by deployment.

## Website-only content update

The first installation creates a key-only `salvium-deploy` account. It can
write only to the website staging directory and may run only the root-owned
website publisher through `sudo`. Subsequent website-only updates use it:

```bash
./deploy/deploy-vps1.sh
```

It builds production output locally and atomically updates only
`/var/www/www.salvium.network`. It does not access the documentation or
explorer web roots, and it does not permit general root commands.

## Documentation-only content update

The documentation repository has an equivalent locked deployment path. It
builds with hash-pinned Python packages, validates the generated site, moves
the staged files into a root-only quarantine directory, and publishes a
root-owned release atomically:

```bash
cd ../salvium_docs
./deploy/deploy-vps1.sh
```

The deployment account accepts public-key authentication only and cannot use
SSH forwarding, a TTY, or either publisher for arbitrary root commands.

`meta-generator.salvium.network` and `demo.salvium.network` are separate tools,
not virtual hosts installed by this website script. Their DNS and application
sources must be provisioned separately before they are advertised as live.
