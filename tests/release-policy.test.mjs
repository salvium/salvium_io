import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { validateApprovedProduct, requireApprovedMetadata } from '../scripts/release-policy.mjs';
const source = JSON.parse(readFileSync('public/downloads/approved-releases.json'));
test('retains the exact approved versions, repositories and binary checksums', () => {
  for (const [key, product] of Object.entries(source.products)) {
    assert.equal(validateApprovedProduct(key, product, 'v1.2.0'), product);
    assert.doesNotThrow(() => requireApprovedMetadata(key, product, structuredClone(product)));
    for (const field of ['sha256', 'url', 'size']) {
      const changed = structuredClone(product);
      changed.platforms.windows[field] = field === 'size' ? 1 : 'changed';
      assert.throws(() => requireApprovedMetadata(key, product, changed), /differs/);
    }
    assert.throws(() => validateApprovedProduct(key, product, 'v9.9.9'), /approval/);
  }
});
test('rejects externally hosted or checksum-free approvals', () => {
  const product = structuredClone(source.products.wallet);
  product.platforms.windows.url = 'https://example.invalid/wallet.zip';
  assert.throws(() => validateApprovedProduct('wallet', product, 'v1.2.0'), /invalid URL/);
  product.platforms.windows = { ...source.products.wallet.platforms.windows, sha256: null };
  assert.throws(() => validateApprovedProduct('wallet', product, 'v1.2.0'), /checksum/);
});
