#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dist_dir="$repo_root/dist"
vps_host="${VPS_HOST:-salvium-deploy@179.66.135.211}"
staging_root=/var/lib/salvium-deploy/www
release_id="$(date -u +%Y%m%dT%H%M%SZ)-$(git -C "$repo_root" rev-parse --short=12 HEAD)"

if [[ -n "$(git -C "$repo_root" status --porcelain --untracked-files=normal)" ]]; then
  printf 'Refusing to deploy a website worktree with uncommitted files.\n' >&2
  exit 1
fi

(
  cd "$repo_root"
  corepack npm ci --ignore-scripts=false
  SITE_URL=https://www.salvium.network \
    SITE_BASE=/ \
    ASTRO_TELEMETRY_DISABLED=1 \
    corepack npm run build
)

test -s "$dist_dir/index.html"
test -s "$dist_dir/about/index.html"
grep -q 'https://www.salvium.network' "$dist_dir/index.html"
grep -q 'https://docs.salvium.network' "$dist_dir/index.html"
grep -q 'https://explorer.salvium.network' "$dist_dir/index.html"
grep -q 'https://x.com/Salvium_Network' "$dist_dir/index.html"
grep -q 'TallGuy955' "$dist_dir/about/index.html"
grep -q 'https://discord.gg/kmTbGGnp2' "$dist_dir/index.html"
grep -Rqs --binary-files=without-match 'v1.2.0' "$dist_dir"
node -e '
  const fs = require("node:fs");
  const data = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  if (data.products?.wallet?.version !== "v1.2.0" || data.products?.cli?.version !== "v1.2.0") process.exit(1);
' "$repo_root/src/data/releases.json"
if grep -RqsE --binary-files=without-match --exclude='*.pdf' \
  'P3rrAjkyYs|YJmdGcdtDt|x\.com/salvium_io|([a-z0-9-]+\.)?salvium\.io|salvium\.github\.io|localhost:4321|fonts\.googleapis\.com|fonts\.gstatic\.com' \
  "$dist_dir"; then
  printf 'Retired website settings remain in dist; refusing deployment.\n' >&2
  exit 1
fi

ssh "$vps_host" \
  "set -e; umask 027; rm -rf '$staging_root/current'; install -d -m 0750 '$staging_root/current'"
rsync --archive --delete --delay-updates "$dist_dir/" "$vps_host:$staging_root/current/"
printf '%s\n' "$release_id" | ssh "$vps_host" "cat >'$staging_root/.release-id'"
ssh "$vps_host" 'sudo -n /usr/local/sbin/publish-salvium-website'

printf 'Deployed %s through %s\n' "$release_id" "$vps_host"
