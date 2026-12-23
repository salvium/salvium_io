import { isDeepStrictEqual } from 'node:util';

const repositories = { wallet: 'salvium-gui', cli: 'salvium' };

export function validateApprovedProduct(key, product, tag) {
  const repository = repositories[key];
  if (!repository || product?.version !== tag || !/^v[0-9]+\.[0-9]+\.[0-9]+(?:[-.][a-zA-Z0-9]+)*$/.test(tag)) {
    throw new Error('The requested release has no operator approval');
  }
  if (product.releaseUrl !== `https://github.com/salvium/${repository}/releases/tag/${tag}`) {
    throw new Error('The approved release page is outside its fixed repository');
  }
  for (const asset of Object.values(product.platforms || {})) {
    if (!asset) continue;
    if (!/^[a-zA-Z0-9_.+-]+$/.test(asset.name) || !/^[0-9a-f]{64}$/.test(asset.sha256 || '') ||
        !Number.isSafeInteger(asset.size) || asset.size <= 0 ||
        asset.url !== `https://github.com/salvium/${repository}/releases/download/${tag}/${asset.name}`) {
      throw new Error('An approved download has an invalid URL, checksum or size');
    }
  }
  return product;
}

export function requireApprovedMetadata(key, expected, actual) {
  validateApprovedProduct(key, expected, expected.version);
  if (!isDeepStrictEqual(expected, actual)) {
    throw new Error('GitHub release metadata differs from the operator-approved manifest; review is required');
  }
}
