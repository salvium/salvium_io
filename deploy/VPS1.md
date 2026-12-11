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

The installer pulls clean Git revisions, builds both static sites, publishes
timestamped releases, backs up Nginx, obtains one certificate for the root,
`www`, and `docs` names, and verifies both HTTPS sites. It is safe to rerun.

The selected refs must exist on GitHub. From the development computer, run:

```bash
cd /home/jonathan/data3/programming/salvium-repos/salvium_io
ssh root@179.66.135.211 \
  'WWW_REF=vps1-refresh DOCS_REF=network-domain-refresh bash -s' \
  < deploy/bootstrap-vps1.sh
```

After both changes are merged to `main`, the shorter command is:

```bash
ssh root@179.66.135.211 'bash -s' \
  < /home/jonathan/data3/programming/salvium-repos/salvium_io/deploy/bootstrap-vps1.sh
```

Set `LETSENCRYPT_EMAIL` in the remote command if certificate notices should go
to an email address. Without it, Certbot registers without email.

## Website-only content update

After the first installation, the local website-only release helper remains
available:

```bash
./deploy/deploy-vps1.sh
```

It builds production output locally and atomically updates only
`/var/www/www.salvium.network`. It does not access the documentation or
explorer web roots.

`meta-generator.salvium.network` and `demo.salvium.network` are separate tools,
not virtual hosts installed by this website script. Their DNS and application
sources must be provisioned separately before they are advertised as live.
