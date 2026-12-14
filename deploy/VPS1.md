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

## First installation or complete update

The installer pulls clean Git revisions and builds both static sites as the
locked `salvium-web` service account. It publishes timestamped releases,
backs up Nginx, obtains one certificate for the root, `www`, and `docs` names,
and verifies both HTTPS sites. It is safe to rerun. From the development
computer, run:

```bash
cd salvium_io
ssh root@179.66.135.211 'bash -s' \
  < deploy/bootstrap-vps1.sh
```

The shared TLS policy enables the standardized `X25519MLKEM768` hybrid
post-quantum key agreement for capable TLS 1.3 clients and retains classical
groups for compatibility. It applies to all HTTPS virtual hosts on VPS1.

Set `LETSENCRYPT_EMAIL` in the remote command if certificate notices should go
to an email address. Without it, Certbot registers without email.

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
