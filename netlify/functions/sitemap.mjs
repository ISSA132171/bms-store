// Plan du site (sitemap.xml) généré à partir des produits actifs.
export default async () => {
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const key = process.env.SUPABASE_ANON_KEY;
  const site = (process.env.URL || '').replace(/\/+$/, '');
  let products = [];
  try {
    const r = await fetch(`${url}/rest/v1/products?active=eq.true&select=id,updated_at&order=updated_at.desc&limit=5000`, { headers: { apikey: key, Authorization: `Bearer ${key}` } });
    if (r.ok) products = await r.json();
  } catch {}
  const pages = ['/', '/boutique', '/services', '/contact', '/assistance', '/suivi', '/livraison', '/retours', '/cgv', '/confidentialite'];
  const u = (loc, lastmod) => `<url><loc>${site}${loc}</loc>${lastmod ? `<lastmod>${lastmod.slice(0, 10)}</lastmod>` : ''}</url>`;
  const xml = `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${pages.map((p) => u(p)).join('')}${products.map((p) => u(`/produit/${p.id}`, p.updated_at)).join('')}</urlset>`;
  return new Response(xml, { headers: { 'content-type': 'application/xml; charset=utf-8', 'cache-control': 'public, max-age=3600' } });
};
