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

log() {
  printf '\n[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"
}

checkout_ref() {
  local repo_url=$1
  local ref=$2
  local destination=$3

  if [[ ! -d "$destination/.git" ]]; then
    git clone "$repo_url" "$destination"
  fi

  git -C "$destination" remote set-url origin "$repo_url"
  git -C "$destination" fetch --prune --tags origin

  if git -C "$destination" rev-parse --verify --quiet "origin/$ref^{commit}" >/dev/null; then
    git -C "$destination" checkout --detach "origin/$ref"
  elif git -C "$destination" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
    git -C "$destination" checkout --detach "$ref"
  else
    printf 'Git ref %s was not found in %s\n' "$ref" "$repo_url" >&2
    exit 1
  fi
  git -C "$destination" reset --hard HEAD
}

check_dns() {
  local host=$1
  local resolved
  resolved="$(getent ahostsv4 "$host" | awk '$3 == "STREAM" {print $1}' | sort -u)"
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
apt-get install -y ca-certificates curl git nginx certbot python3-venv rsync

if [[ -z "$PUBLIC_IP" ]]; then
  PUBLIC_IP="$(curl -4fsS https://api.ipify.org)"
fi

node_major=0
if command -v node >/dev/null 2>&1; then
  node_major="$(node -p 'Number(process.versions.node.split(".")[0])')"
fi
if (( node_major < 22 )); then
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi

install -d -m 0755 "$SOURCE_ROOT" "$WWW_ROOT/releases" "$DOCS_ROOT/releases" "$ACME_ROOT"

log "Pulling website ref $WWW_REF"
checkout_ref "$WWW_REPO_URL" "$WWW_REF" "$WWW_SOURCE"

log 'Building www.salvium.network'
(
  cd "$WWW_SOURCE"
  npm ci
  SITE_URL=https://www.salvium.network SITE_BASE=/ ASTRO_TELEMETRY_DISABLED=1 npm run build
)
test -s "$WWW_SOURCE/dist/index.html"
test -s "$WWW_SOURCE/dist/about/index.html"
grep -q 'https://www.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://docs.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://explorer.salvium.network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://x.com/Salvium_Network' "$WWW_SOURCE/dist/index.html"
grep -q 'https://discord.gg/kmTbGGnp2' "$WWW_SOURCE/dist/index.html"
grep -q 'TallGuy955' "$WWW_SOURCE/dist/about/index.html"
if grep -RqsE --binary-files=without-match --exclude='*.pdf' \
  'P3rrAjkyYs|YJmdGcdtDt|x\.com/salvium_io|([a-z0-9-]+\.)?salvium\.io|salvium\.github\.io|localhost:4321' \
  "$WWW_SOURCE/dist"; then
  printf 'The website build still contains retired domains or settings.\n' >&2
  exit 1
fi

log "Pulling documentation ref $DOCS_REF"
checkout_ref "$DOCS_REPO_URL" "$DOCS_REF" "$DOCS_SOURCE"
python3 -m venv "$DOCS_VENV"
"$DOCS_VENV/bin/pip" install --disable-pip-version-check -r "$DOCS_SOURCE/requirements.txt"

log 'Building docs.salvium.network'
(
  cd "$DOCS_SOURCE"
  NO_MKDOCS_2_WARNING=1 "$DOCS_VENV/bin/mkdocs" build --strict
)
test -s "$DOCS_SOURCE/site/index.html"
grep -q 'docs.salvium.network' "$DOCS_SOURCE/site/sitemap.xml"
grep -Rqs 'TallGuy955' "$DOCS_SOURCE/site"
grep -q 'docs.salvium.network' "$DOCS_SOURCE/site/CNAME"
grep -Rqs 'https://x.com/SalviumNetworx' "$DOCS_SOURCE/site"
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
rsync -a --delete "$WWW_SOURCE/dist/" "$WWW_RELEASE/"
rsync -a --delete "$DOCS_SOURCE/site/" "$DOCS_RELEASE/"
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
