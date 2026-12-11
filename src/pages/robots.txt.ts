import type { APIRoute } from 'astro';

export const GET: APIRoute = ({ site }) => {
  const siteURL = site ?? new URL('http://localhost:4321');
  const sitemapURL = new URL('/sitemap-index.xml', siteURL);

  return new Response(`User-agent: *\nAllow: /\n\nSitemap: ${sitemapURL}\n`, {
    headers: { 'Content-Type': 'text/plain; charset=utf-8' },
  });
};
