#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dist_dir="$repo_root/dist"
vps_host="${VPS_HOST:-root@179.66.135.211}"
site_root="/var/www/www.salvium.network"
release_id="$(date -u +%Y%m%dT%H%M%SZ)"
remote_release="$site_root/releases/$release_id"

(cd "$repo_root" && \
  SITE_URL=https://www.salvium.network \
  SITE_BASE=/ \
  ASTRO_TELEMETRY_DISABLED=1 \
  corepack npm run build)

test -s "$dist_dir/index.html"
test -s "$dist_dir/about/index.html"
grep -q 'https://www.salvium.network' "$dist_dir/index.html"
grep -q 'https://docs.salvium.network' "$dist_dir/index.html"
grep -q 'https://explorer.salvium.network' "$dist_dir/index.html"
grep -q 'https://x.com/Salvium_Network' "$dist_dir/index.html"
grep -q 'TallGuy955' "$dist_dir/about/index.html"
grep -q 'https://discord.gg/kmTbGGnp2' "$dist_dir/index.html"
if grep -RqsE --binary-files=without-match --exclude='*.pdf' \
  'P3rrAjkyYs|YJmdGcdtDt|x\.com/salvium_io|([a-z0-9-]+\.)?salvium\.io|salvium\.github\.io|localhost:4321' \
  "$dist_dir"; then
  printf 'Old website settings remain in dist; refusing deployment.\n' >&2
  exit 1
fi

ssh "$vps_host" "install -d -m 0755 '$site_root/releases' '$remote_release'"
rsync --archive --delete --delay-updates "$dist_dir/" "$vps_host:$remote_release/"
ssh "$vps_host" "
  test -s '$remote_release/index.html'
  ln -sfn '$remote_release' '$site_root/current.new'
  mv -Tf '$site_root/current.new' '$site_root/current'
  nginx -t
  systemctl reload nginx
  find '$site_root/releases' -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\\n' \
    | sort -nr | tail -n +6 | cut -d' ' -f2- | xargs -r rm -rf --
"

printf 'Deployed %s to %s\n' "$release_id" "$vps_host"
