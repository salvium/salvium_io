#!/usr/bin/env bash
set -Eeuo pipefail

# Run this script as root on VPS1. It is safe to rerun: both sites are built
# from clean Git revisions, published as timestamped releases, and switched
# atomically. explorer.salvium.network is never selected or modified.

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  printf 'Run this script as root.\n' >&2
  exit 1
fi

WWW_REPO_URL="${WWW_REPO_URL:-https://github.com/salvium/salvium_io.git}"
WWW_REF="${WWW_REF:-main}"
DOCS_REPO_URL="${DOCS_REPO_URL:-https://github.com/salvium/salvium_docs.git}"
DOCS_REF="${DOCS_REF:-main}"
SOURCE_ROOT="${SOURCE_ROOT:-/opt/salvium-web}"
BUILD_USER="${BUILD_USER:-salvium-web}"
DEPLOY_USER="${DEPLOY_USER:-salvium-deploy}"
WWW_SOURCE="$SOURCE_ROOT/www"
DOCS_SOURCE="$SOURCE_ROOT/docs"
DOCS_VENV="$SOURCE_ROOT/docs-venv"
WWW_ROOT=/var/www/www.salvium.network
DOCS_ROOT=/var/www/docs.salvium.network
ACME_ROOT=/var/www/letsencrypt
CERT_NAME=www.salvium.network
PUBLIC_IP="${PUBLIC_IP:-}"
RELEASE_ID="$(date -u +%Y%m%dT%H%M%SZ)"
NGINX_BACKUP="/root/nginx-before-salvium-$RELEASE_ID.tar.gz"
DOCS_LOCK="$DOCS_SOURCE/requirements.lock"
SALVIUM_GUI_RELEASE_TAG="${SALVIUM_GUI_RELEASE_TAG:-v1.2.0}"
SALVIUM_CLI_RELEASE_TAG="${SALVIUM_CLI_RELEASE_TAG:-v1.2.0}"

log() {
  printf '\n[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"
}

as_build_user() {
  runuser -u "$BUILD_USER" -- env HOME="$SOURCE_ROOT" "$@"
}

checkout_ref() {
  local repo_url=$1
  local ref=$2
  local destination=$3

  if [[ ! -d "$destination/.git" ]]; then
    as_build_user git clone "$repo_url" "$destination"
  fi

  as_build_user git -C "$destination" reset --hard HEAD
  as_build_user git -C "$destination" clean -fdx
  as_build_user git -C "$destination" remote set-url origin "$repo_url"
  as_build_user git -C "$destination" fetch --prune --tags origin

  if as_build_user git -C "$destination" rev-parse --verify --quiet "origin/$ref^{commit}" >/dev/null; then
    as_build_user git -C "$destination" checkout --detach "origin/$ref"
  elif as_build_user git -C "$destination" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
    as_build_user git -C "$destination" checkout --detach "$ref"
  else
    printf 'Git ref %s was not found in %s\n' "$ref" "$repo_url" >&2
    exit 1
  fi
  as_build_user git -C "$destination" reset --hard HEAD
  as_build_user git -C "$destination" clean -fdx
}

check_dns() {
  local host=$1
  local resolved
  resolved="$(getent ahostsv4 "$host" | awk '$2 == "STREAM" {print $1}' | sort -u)"
  if ! grep -Fxq "$PUBLIC_IP" <<<"$resolved"; then
    printf '%s must resolve to VPS1 IPv4 %s before TLS setup. Current IPv4: %s\n' \
      "$host" "$PUBLIC_IP" "${resolved:-none}" >&2
    exit 1
  fi
}

disable_conflicting_hosts() {
  local enabled target name
  install -d -m 0700 /root/nginx-disabled-salvium
  for enabled in /etc/nginx/sites-enabled/*; do
    [[ -e "$enabled" || -L "$enabled" ]] || continue
    name="$(basename "$enabled")"
    [[ "$name" == www.salvium.network || "$name" == docs.salvium.network ]] && continue
    target="$(readlink -f "$enabled" 2>/dev/null || printf '%s' "$enabled")"
    [[ -f "$target" ]] || continue
    if grep -Eq 'server_name[[:space:]]+([^;]*[[:space:]])?(salvium\.network|www\.salvium\.network|docs\.salvium\.network)([[:space:];])' "$target"; then
      cp -a "$target" "/root/nginx-disabled-salvium/${name}.${RELEASE_ID}"
      unlink "$enabled"
      printf 'Disabled superseded site link: %s\n' "$enabled"
    fi
  done
}

prune_releases() {
  local release_root=$1
  find "$release_root" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' \
    | sort -nr \
    | tail -n +6 \
    | cut -d' ' -f2- \
    | while IFS= read -r old_release; do
        [[ -n "$old_release" ]] && rm -rf -- "$old_release"
      done
}

log 'Installing required packages'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl git nginx certbot nodejs python3-venv rsync sudo

if [[ -z "$PUBLIC_IP" ]]; then
  PUBLIC_IP="$(curl -4fsS https://api.ipify.org)"
fi

node -e 'const [major, minor] = process.versions.node.split(".").map(Number); process.exit(major > 22 || (major === 22 && minor >= 12) ? 0 : 1)' || {
  printf 'Node.js 22.12 or newer is required; install it from a trusted OS package repository.\n' >&2
  exit 1
}

if ! getent group "$BUILD_USER" >/dev/null; then
  groupadd --system "$BUILD_USER"
fi
if ! id -u "$BUILD_USER" >/dev/null 2>&1; then
  useradd --system --gid "$BUILD_USER" --home-dir "$SOURCE_ROOT" --shell /usr/sbin/nologin "$BUILD_USER"
fi
install -d -o "$BUILD_USER" -g "$BUILD_USER" -m 0750 "$SOURCE_ROOT"
chown -R "$BUILD_USER:$BUILD_USER" "$SOURCE_ROOT"

if ! id -u "$DEPLOY_USER" >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash "$DEPLOY_USER"
fi
passwd --lock "$DEPLOY_USER" >/dev/null 2>&1 || true
install -d -o "$DEPLOY_USER" -g "$DEPLOY_USER" -m 0750 \
  "/var/lib/$DEPLOY_USER/www" "/var/lib/$DEPLOY_USER/docs"
install -d -o root -g root -m 0700 \
  /var/lib/salvium-publish/www /var/lib/salvium-publish/docs
install -d -o "$DEPLOY_USER" -g "$DEPLOY_USER" -m 0700 "/home/$DEPLOY_USER/.ssh"
if [[ -s /root/.ssh/authorized_keys ]]; then
  awk '$1 ~ /^(ssh-ed25519|ssh-rsa|ecdsa-)/ {print}' /root/.ssh/authorized_keys \
    >"/home/$DEPLOY_USER/.ssh/authorized_keys"
  chown "$DEPLOY_USER:$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh/authorized_keys"
  chmod 0600 "/home/$DEPLOY_USER/.ssh/authorized_keys"
fi

cat >/etc/ssh/sshd_config.d/70-salvium-deploy.conf <<EOF
Match User $DEPLOY_USER
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    AuthenticationMethods publickey
    AllowAgentForwarding no
    AllowTcpForwarding no
    X11Forwarding no
    PermitTunnel no
    PermitTTY no
    PermitUserRC no
EOF
sshd -t
systemctl reload ssh

install -d -m 0755 "$WWW_ROOT/releases" "$DOCS_ROOT/releases" "$ACME_ROOT"

log "Pulling website ref $WWW_REF"
checkout_ref "$WWW_REPO_URL" "$WWW_REF" "$WWW_SOURCE"

log 'Installing the restricted website publisher'
install -m 0755 "$WWW_SOURCE/deploy/publish-salvium-website" \
  /usr/local/sbin/publish-salvium-website
printf '%s\n' \
  "$DEPLOY_USER ALL=(root) NOPASSWD: /usr/local/sbin/publish-salvium-website" \
  >/etc/sudoers.d/salvium-website-deploy
chmod 0440 /etc/sudoers.d/salvium-website-deploy
visudo -cf /etc/sudoers.d/salvium-website-deploy >/dev/null

log 'Building www.salvium.network'
as_build_user bash -c '
  set -euo pipefail
  cd "$1"
  npm ci --ignore-scripts=false
  SITE_URL=https://www.salvium.network SITE_BASE=/ ASTRO_TELEMETRY_DISABLED=1 \
    SALVIUM_GUI_RELEASE_TAG="$2" SALVIUM_CLI_RELEASE_TAG="$3" npm run build
' _ "$WWW_SOURCE" "$SALVIUM_GUI_RELEASE_TAG" "$SALVIUM_CLI_RELEASE_TAG"
test -s "$WWW_SOURCE/dist/index.html"
test -s "$WWW_SOURCE/dist/about/index.html"
grep -q 'https://www.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://docs.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://explorer.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://x.com/Salvium_Network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://discord.gg/kmTbGGnp2' "$WWW_SOURCE/dist/index.html"
grep -q 'TallGuy955' "$WWW_SOURCE/dist/about/index.html"
grep -Rqs --binary-files=without-match 'v1.2.0' "$WWW_SOURCE/dist"
as_build_user node -e '
  const fs = require("node:fs");
  const data = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  if (data.products?.wallet?.version !== process.argv[2] || data.products?.cli?.version !== process.argv[3]) process.exit(1);
' "$WWW_SOURCE/src/data/releases.json" "$SALVIUM_GUI_RELEASE_TAG" "$SALVIUM_CLI_RELEASE_TAG"
if grep -RqsE --binary-files=without-match --exclude='*.pdf' \
  'P3rrAjkyYs|YJmdGcdtDt|x\.com/salvium_io|([a-z0-9-]+\.)?salvium\.io|salvium\.github\.io|localhost:4321|fonts\.googleapis\.com|fonts\.gstatic\.com' \
  "$WWW_SOURCE/dist"; then
  printf 'The website build still contains retired domains or settings.\n' >&2
  exit 1
fi

log "Pulling documentation ref $DOCS_REF"
checkout_ref "$DOCS_REPO_URL" "$DOCS_REF" "$DOCS_SOURCE"
test -s "$DOCS_LOCK"

log 'Installing the restricted documentation publisher'
install -m 0755 "$DOCS_SOURCE/deploy/publish-salvium-docs" \
  /usr/local/sbin/publish-salvium-docs
printf '%s\n' \
  "$DEPLOY_USER ALL=(root) NOPASSWD: /usr/local/sbin/publish-salvium-docs" \
  >/etc/sudoers.d/salvium-docs-deploy
chmod 0440 /etc/sudoers.d/salvium-docs-deploy
visudo -cf /etc/sudoers.d/salvium-docs-deploy >/dev/null

as_build_user python3 -m venv --clear "$DOCS_VENV"
as_build_user "$DOCS_VENV/bin/pip" install \
  --disable-pip-version-check --require-hashes -r "$DOCS_LOCK"

log 'Building docs.salvium.network'
as_build_user bash -c '
  set -euo pipefail
  cd "$1"
  NO_MKDOCS_2_WARNING=1 "$2/bin/mkdocs" build --strict
' _ "$DOCS_SOURCE" "$DOCS_VENV"
test -s "$DOCS_SOURCE/site/index.html"
grep -q 'docs.salvium.network' "$DOCS_SOURCE/site/sitemap.xml"
grep -Rqs 'TallGuy955' "$DOCS_SOURCE/site"
grep -q 'docs.salvium.network' "$DOCS_SOURCE/site/CNAME"
grep -Rqs 'https://x.com/Salvium_Network' "$DOCS_SOURCE/site"
if grep -RqsE --binary-files=without-match --exclude='*.pdf' \
  'x\.com/salvium_io|([a-z0-9-]+\.)?salvium\.io|salvium\.github\.io|discord\.gg/(salvium|gvbyNQQ86p)' \
  "$DOCS_SOURCE/site"; then
  printf 'The documentation build still contains retired domains or invites.\n' >&2
  exit 1
fi

log 'Publishing atomic releases'
WWW_RELEASE="$WWW_ROOT/releases/$RELEASE_ID"
DOCS_RELEASE="$DOCS_ROOT/releases/$RELEASE_ID"
install -d -m 0755 "$WWW_RELEASE" "$DOCS_RELEASE"
rsync -a --delete --chown=root:root --chmod=D0755,F0644 \
  "$WWW_SOURCE/dist/" "$WWW_RELEASE/"
rsync -a --delete --chown=root:root --chmod=D0755,F0644 \
  "$DOCS_SOURCE/site/" "$DOCS_RELEASE/"
ln -sfn "$WWW_RELEASE" "$WWW_ROOT/current.new"
mv -Tf "$WWW_ROOT/current.new" "$WWW_ROOT/current"
ln -sfn "$DOCS_RELEASE" "$DOCS_ROOT/current.new"
mv -Tf "$DOCS_ROOT/current.new" "$DOCS_ROOT/current"

if [[ "${SKIP_DNS_CHECK:-0}" != 1 ]]; then
  log "Checking DNS against VPS1 address $PUBLIC_IP"
  check_dns salvium.network
  check_dns www.salvium.network
  check_dns docs.salvium.network
fi

log 'Backing up and configuring Nginx without touching the explorer host'
tar -C /etc -czf "$NGINX_BACKUP" nginx
disable_conflicting_hosts
install -m 0644 "$WWW_SOURCE/deploy/nginx/www.salvium.network.bootstrap.conf" \
  /etc/nginx/sites-available/www.salvium.network
install -m 0644 "$WWW_SOURCE/deploy/nginx/docs.salvium.network.bootstrap.conf" \
  /etc/nginx/sites-available/docs.salvium.network
install -m 0644 "$WWW_SOURCE/deploy/nginx/default.conf" \
  /etc/nginx/sites-available/default
install -m 0644 "$WWW_SOURCE/deploy/nginx/ssl-hardening.conf" \
  /etc/nginx/conf.d/ssl-hardening.conf
ln -sfn /etc/nginx/sites-available/www.salvium.network /etc/nginx/sites-enabled/www.salvium.network
ln -sfn /etc/nginx/sites-available/docs.salvium.network /etc/nginx/sites-enabled/docs.salvium.network
nginx -t
systemctl enable --now nginx
systemctl reload nginx

log 'Obtaining or expanding the TLS certificate'
certbot_args=(
  certonly --webroot -w "$ACME_ROOT"
  --cert-name "$CERT_NAME"
  -d salvium.network -d www.salvium.network -d docs.salvium.network
  --non-interactive --agree-tos --expand --keep-until-expiring
)
if [[ -n "${LETSENCRYPT_EMAIL:-}" ]]; then
  certbot_args+=(--email "$LETSENCRYPT_EMAIL")
else
  certbot_args+=(--register-unsafely-without-email)
fi
certbot "${certbot_args[@]}"

install -m 0644 "$WWW_SOURCE/deploy/nginx/www.salvium.network.conf" \
  /etc/nginx/sites-available/www.salvium.network
install -m 0644 "$WWW_SOURCE/deploy/nginx/docs.salvium.network.conf" \
  /etc/nginx/sites-available/docs.salvium.network
install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
cat >/etc/letsencrypt/renewal-hooks/deploy/reload-nginx <<'HOOK'
#!/usr/bin/env bash
set -e
if ! nginx_check="$(nginx -t 2>&1)"; then
  printf '%s\n' "$nginx_check" >&2
  exit 1
fi
systemctl reload nginx
HOOK
chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx

nginx -t
systemctl reload nginx
systemctl enable --now certbot.timer 2>/dev/null || true

log 'Verifying both HTTPS virtual hosts'
curl -fsS --resolve "www.salvium.network:443:127.0.0.1" \
  https://www.salvium.network/ >/dev/null
curl -fsS --resolve "docs.salvium.network:443:127.0.0.1" \
  https://docs.salvium.network/ >/dev/null

prune_releases "$WWW_ROOT/releases"
prune_releases "$DOCS_ROOT/releases"

printf '\nDeployment complete.\n'
printf '  Website:      https://www.salvium.network\n'
printf '  Documentation: https://docs.salvium.network\n'
printf '  Nginx backup: %s\n' "$NGINX_BACKUP"
printf '  Explorer: untouched\n'
