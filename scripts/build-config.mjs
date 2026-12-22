// Génère public/config.js et public/robots.txt à partir des variables d'environnement Netlify.
// Seules l'URL du projet et la clé PUBLIQUE (anon) vont dans le navigateur.
// La clé service_role reste côté serveur (fonctions Netlify) et n'est jamais écrite ici.
import { writeFileSync } from 'node:fs';

const url = (process.env.SUPABASE_URL || '').trim().replace(/\/+$/, '');
const anon = (process.env.SUPABASE_ANON_KEY || '').trim();

if (!/^https:\/\/.+/.test(url) || anon.length < 20) {
  console.error('\n❌ Variables manquantes : définissez SUPABASE_URL et SUPABASE_ANON_KEY dans Netlify > Site configuration > Environment variables.\n');
  process.exit(1);
}
if (process.env.SUPABASE_SERVICE_ROLE_KEY && process.env.SUPABASE_SERVICE_ROLE_KEY.trim() === anon) {
  console.error('\n❌ SUPABASE_ANON_KEY contient la clé service_role : utilisez la clé « anon public ».\n');
  process.exit(1);
}

writeFileSync('public/config.js', `window.BMS_CONFIG=${JSON.stringify({ supabaseUrl: url, supabaseAnonKey: anon })};\n`);

const site = (process.env.URL || '').replace(/\/+$/, '');
writeFileSync('public/robots.txt', `User-agent: *\nDisallow: /admin\nDisallow: /compte\nDisallow: /commande\nDisallow: /confirmation\nAllow: /\n${site ? `Sitemap: ${site}/sitemap.xml\n` : ''}`);

console.log('✅ config.js et robots.txt générés.');
