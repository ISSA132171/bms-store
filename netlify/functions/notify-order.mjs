// Alerte e-mail à l'administrateur pour chaque nouvelle commande.
// Appelée par le site juste après la validation d'une commande.
// Utilise la clé service_role (variable d'environnement Netlify, jamais exposée au navigateur).
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const gnf = (n) => new Intl.NumberFormat('fr-FR').format(Math.round(+n || 0)) + ' GNF';
const PAY = { cod: 'Paiement à la livraison', om: 'Orange Money', momo: 'MTN Mobile Money' };

export default async (req) => {
  if (req.method !== 'POST') return json({ error: 'Méthode non autorisée' }, 405);
  const { order_no } = await req.json().catch(() => ({}));
  if (!/^BM-\d{6}-[A-Z0-9]{5}$/.test(order_no || '')) return json({ error: 'Numéro invalide' }, 400);

  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return json({ ok: false, reason: 'Configuration serveur incomplète' }, 500);
  const h = { apikey: key, Authorization: `Bearer ${key}`, 'content-type': 'application/json' };

  const r = await fetch(`${url}/rest/v1/orders?order_no=eq.${encodeURIComponent(order_no)}&select=*,items:order_items(*)`, { headers: h });
  const [o] = r.ok ? await r.json() : [];
  // Une seule alerte par commande, et seulement pour une commande récente (anti-abus)
  if (!o || o.notified_at || Date.now() - Date.parse(o.created_at) > 15 * 60 * 1000) return json({ ok: true, skipped: true });

  // Réserve la notification (évite les doublons si la fonction est appelée deux fois)
  const lock = await fetch(`${url}/rest/v1/orders?id=eq.${o.id}&notified_at=is.null`, {
    method: 'PATCH', headers: { ...h, Prefer: 'return=representation' }, body: JSON.stringify({ notified_at: new Date().toISOString() }),
  });
  if (!lock.ok || !(await lock.json()).length) return json({ ok: true, skipped: true });

  const resendKey = process.env.RESEND_API_KEY;
  if (!resendKey) return json({ ok: true, email: false, reason: 'RESEND_API_KEY non configurée' });

  const s = await fetch(`${url}/rest/v1/settings?id=eq.1&select=email`, { headers: h }).then((x) => x.json()).catch(() => []);
  const to = process.env.NOTIFY_TO || s?.[0]?.email;
  if (!to) return json({ ok: true, email: false });

  const site = (process.env.URL || '').replace(/\/+$/, '');
  const rows = o.items.map((i) => `<tr><td style="padding:6px 0">${esc(i.name)}${i.size ? ' / ' + esc(i.size) : ''}${i.color ? ' / ' + esc(i.color) : ''} × ${i.qty}</td><td style="text-align:right">${gnf(i.unit_price * i.qty)}</td></tr>`).join('');
  const html = `<div style="font-family:Arial,sans-serif;max-width:560px">
<h2 style="color:#b7860b">Nouvelle commande ${esc(o.order_no)}</h2>
<p><b>${esc(o.customer_name)}</b> — <a href="tel:${esc(o.customer_phone)}">${esc(o.customer_phone)}</a><br>${esc(o.address)}, ${esc(o.quartier)}, ${esc(o.city)}${o.notes ? `<br><i>Note : ${esc(o.notes)}</i>` : ''}</p>
<table style="width:100%;border-collapse:collapse">${rows}
<tr><td style="padding-top:8px">Livraison</td><td style="text-align:right">${o.fee_pending ? 'À confirmer' : gnf(o.delivery_fee)}</td></tr>
<tr><td><b>Total</b></td><td style="text-align:right"><b>${gnf(o.total)}</b></td></tr></table>
<p>Paiement : ${PAY[o.payment_method] || esc(o.payment_method)} (à vérifier)</p>
${site ? `<p><a href="${site}/admin" style="background:#22b360;color:#fff;padding:10px 16px;border-radius:8px;text-decoration:none">Ouvrir le tableau de bord</a></p>` : ''}
<p><a href="https://wa.me/${esc(o.customer_phone.replace(/\D/g, ''))}">Écrire au client sur WhatsApp</a></p></div>`;

  const sent = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${resendKey}`, 'content-type': 'application/json' },
    body: JSON.stringify({ from: process.env.NOTIFY_FROM || "BM's STORE <onboarding@resend.dev>", to: [to], subject: `🛍️ Nouvelle commande ${o.order_no} — ${gnf(o.total)}`, html }),
  });
  if (!sent.ok) {
    // On libère le verrou pour permettre un nouvel essai
    await fetch(`${url}/rest/v1/orders?id=eq.${o.id}`, { method: 'PATCH', headers: h, body: JSON.stringify({ notified_at: null }) });
    return json({ ok: false, email: false, reason: await sent.text() }, 502);
  }
  return json({ ok: true, email: true });
};
