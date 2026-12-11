// build-redirects.mjs — emit static meta-refresh stubs in dist/ for every
// legacy URL the Jekyll site exposed via jekyll-redirect-from. Without
// these, inbound links from search engines, blog posts, AMAs, and audit
// reports would 404 in the SPA. Real static HTML (200 OK) rather than
// relying on a 404 catch-all so the redirect is fast, search-engine
// friendly, and works with JavaScript disabled.
//
// Each entry: [<old path under dist/>, <target URL>].
//   - Internal targets (start with '/') route inside the Astro app.
//   - Absolute targets go to docs.salvium.network for the migrated KB.
//
// Run from postbuild after Astro emits dist/. Internal target paths are
// PREFIXED with the configured BASE so the same script works for local
// preview and production. Both use `/` unless a different base is supplied.

import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';

const BASE = (process.env.SITE_BASE ?? '/').replace(/\/+$/, '');
const prefix = (p) => (p.startsWith('http') ? p : (BASE + (p.startsWith('/') ? p : '/' + p)));

const REDIRECTS = [
  // Top-level legacy routes. Only entries whose old path WASN'T already
  // an Astro route — `/exchanges`, `/papers`, `/pools` are real pages
  // now and would self-redirect (infinite loop) if we listed them here.
  ['about-salvium',   prefix('/about')],
  ['road-map',        prefix('/roadmap')],
  ['downloads',       prefix('/download')],
  ['engage',          prefix('/community')],
  ['brand-toolkit',   prefix('/tools')],

  // Knowledge base — root + every subpath the old site published. The docs
  // moved to docs.salvium.network with a different URL structure, so all of
  // these land at the docs home rather than guessing per-page mappings.
  ['salvium-knowledge-base',                                       'https://docs.salvium.network/'],
  ['salvium-knowledge-base/about-privacy',                          'https://docs.salvium.network/'],
  ['salvium-knowledge-base/asynchronous-transactions-at',           'https://docs.salvium.network/'],
  ['salvium-knowledge-base/audit-manual-validation-process',        'https://docs.salvium.network/'],
  ['salvium-knowledge-base/audits',                                 'https://docs.salvium.network/'],
  ['salvium-knowledge-base/calculating-current-yield',              'https://docs.salvium.network/'],
  ['salvium-knowledge-base/compliance-statement',                   'https://docs.salvium.network/'],
  ['salvium-knowledge-base/daemon-rpc',                             'https://docs.salvium.network/'],
  ['salvium-knowledge-base/desktop-wallet-user-guide',              'https://docs.salvium.network/'],
  ['salvium-knowledge-base/exchange-mode-in-salvium-cli-wallet',    'https://docs.salvium.network/'],
  ['salvium-knowledge-base/explorer',                               'https://docs.salvium.network/'],
  ['salvium-knowledge-base/funding-and-token-allocation',           'https://docs.salvium.network/'],
  ['salvium-knowledge-base/get-started-with-salvium',               'https://docs.salvium.network/'],
  ['salvium-knowledge-base/how-to-get-involved',                    'https://docs.salvium.network/'],
  ['salvium-knowledge-base/mining-and-emissions',                   'https://docs.salvium.network/'],
  ['salvium-knowledge-base/project-roadmap',                        'https://docs.salvium.network/'],
  ['salvium-knowledge-base/project-team-and-history',               'https://docs.salvium.network/'],
  ['salvium-knowledge-base/protocol_tx',                            'https://docs.salvium.network/'],
  ['salvium-knowledge-base/salvium-litepaper',                      'https://docs.salvium.network/'],
  ['salvium-knowledge-base/salvium-supply-audit',                   'https://docs.salvium.network/'],
  ['salvium-knowledge-base/salvium-treasury-report-q3-2024',        'https://docs.salvium.network/'],
  ['salvium-knowledge-base/salvium-wallet-cli-user-guide',          'https://docs.salvium.network/'],
  ['salvium-knowledge-base/staking-and-yield',                      'https://docs.salvium.network/'],
  ['salvium-knowledge-base/supply-and-market-cap',                  'https://docs.salvium.network/'],
  ['salvium-knowledge-base/the-salvium-protocol-and-smart-contracts', 'https://docs.salvium.network/'],
  ['salvium-knowledge-base/wallet-rpc',                             'https://docs.salvium.network/'],
  ['salvium-knowledge-base/what-is-salvium',                        'https://docs.salvium.network/'],
];

function html(target) {
  const safeTarget = target.replace(/"/g, '&quot;');
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta http-equiv="refresh" content="0; URL=${safeTarget}">
  <link rel="canonical" href="${safeTarget}">
  <meta name="robots" content="noindex">
  <title>Redirecting&hellip;</title>
</head>
<body>
  <p>Redirecting to <a href="${safeTarget}">${safeTarget}</a>&hellip;</p>
  <script>
    (function () {
      var t = ${JSON.stringify(target)};
      var qs = window.location.search || '';
      var hash = window.location.hash || '';
      // Only append qs/hash to internal targets — external docs URLs own
      // their own query semantics and we don't want to leak them.
      if (t.charAt(0) === '/') t = t + qs + hash;
      window.location.replace(t);
    }());
  </script>
</body>
</html>
`;
}

const distDir = process.argv[2] || 'dist';
let count = 0;
for (const [oldPath, target] of REDIRECTS) {
  const file = join(distDir, oldPath, 'index.html');
  await mkdir(dirname(file), { recursive: true });
  await writeFile(file, html(target), 'utf-8');
  count++;
}
console.log(`build-redirects: wrote ${count} redirect stubs → ${distDir}/`);
