# BM's STORE — Mise en ligne avec Supabase + Netlify

Ce dossier contient la boutique complète :

| Élément | Rôle |
|---|---|
| `public/` | Le site (pages, design, logo, code de l'application) |
| `supabase/schema.sql` | La base de données : produits, commandes, clients, avis, paramètres, sécurité |
| `netlify/functions/` | Fonctions serveur : alerte e-mail à chaque commande, plan du site pour Google |
| `netlify.toml` | Configuration Netlify (URLs propres, sécurité, build) |
| `scripts/build-config.mjs` | Injecte vos clés publiques au moment de la mise en ligne |

Durée totale : environ 30 minutes. Tout est gratuit pour démarrer.

---

## Étape 1 — Créer la base de données (Supabase)

1. Allez sur **https://supabase.com** → *Start your project* → connectez-vous (avec GitHub ou e-mail).
2. *New project* :
   - **Name** : `bms-store`
   - **Database password** : générez-en un et **conservez-le** dans un endroit sûr.
   - **Region** : *West EU (Paris)* ou *West EU (London)* — le plus proche de la Guinée.
3. Attendez 1 à 2 minutes que le projet soit prêt.
4. Menu de gauche → **SQL Editor** → *New query*.
5. Ouvrez le fichier `supabase/schema.sql`, copiez **tout** son contenu, collez-le, puis cliquez **Run**.
   → Le message « Success. No rows returned » confirme que tout est créé.

## Étape 2 — Réglages de connexion (Supabase)

Menu **Authentication** :

1. **Sign In / Providers → Email** : laissez *Email* activé. Gardez *Confirm email* activé (recommandé).
2. **URL Configuration** (à compléter après l'étape 4, quand vous aurez l'adresse Netlify) :
   - **Site URL** : `https://votre-site.netlify.app`
   - **Redirect URLs** : ajoutez `https://votre-site.netlify.app/compte`
3. (Recommandé) **Emails → SMTP Settings** : le service e-mail intégré de Supabase n'envoie que quelques e-mails par heure. Pour une vraie boutique, branchez un service SMTP (par exemple Resend, voir étape 7) pour les e-mails de confirmation et de mot de passe oublié.

## Étape 3 — Récupérer vos clés (Supabase)

**Project Settings → API** (ou *Data API* / *API Keys*). Notez :

- **Project URL** → ressemble à `https://abcdxyz.supabase.co`
- **anon public** key → clé publique, peut aller dans le navigateur
- **service_role** key → **SECRÈTE**. Ne la mettez jamais dans le code, uniquement dans Netlify.

## Étape 4 — Mettre le site en ligne (GitHub + Netlify)

Netlify a besoin de construire le site (fonctions serveur), il faut donc passer par GitHub :

1. Créez un compte sur **https://github.com** → *New repository* → nom `bms-store` → **Private** → *Create*.
2. Sur la page du dépôt : *uploading an existing file* → glissez **tout le contenu** de ce dossier (les dossiers `public`, `supabase`, `netlify`, `scripts` et les fichiers `netlify.toml`, `.gitignore`, `LISEZMOI.md`) → *Commit changes*.
3. Allez sur **https://app.netlify.com** → *Add new site* → *Import an existing project* → **GitHub** → choisissez `bms-store`.
4. Les réglages sont lus automatiquement depuis `netlify.toml`. Avant de déployer, ouvrez **Environment variables** (ou après : *Site configuration → Environment variables*) et ajoutez :

| Variable | Valeur |
|---|---|
| `SUPABASE_URL` | votre Project URL |
| `SUPABASE_ANON_KEY` | la clé **anon public** |
| `SUPABASE_SERVICE_ROLE_KEY` | la clé **service_role** (secrète) |
| `RESEND_API_KEY` | facultatif, voir étape 7 |

5. **Deploy**. Après 1 minute, votre site est en ligne à une adresse `https://xxxx.netlify.app`.
   - Vous pouvez la renommer : *Site configuration → Change site name* (ex. `bms-store.netlify.app`).
6. Retournez à l'**étape 2.2** pour coller cette adresse dans Supabase.

> Si vous modifiez une variable d'environnement plus tard : *Deploys → Trigger deploy → Deploy site*.

## Étape 5 — Devenir administrateur

1. Sur votre site, allez dans **Mon compte → Créer un compte** avec l'e-mail `issasidibe1321@gmail.com` et confirmez l'e-mail reçu.
2. Dans Supabase → **SQL Editor** → *New query*, exécutez :

```sql
update public.profiles set role = 'admin' where email = 'issasidibe1321@gmail.com';
```

3. Reconnectez-vous sur le site : un bouton **Administration** apparaît dans *Mon compte* (aussi accessible via `/admin`).

Pour ajouter un autre administrateur plus tard, même commande avec son e-mail. Personne ne peut se donner ce rôle depuis le site.

## Étape 6 — Remplir la boutique

Dans **Administration** :

1. **Paramètres** : vérifiez téléphone, WhatsApp (`224620323372`), e-mail, frais de livraison, moyens de paiement (Orange Money / MTN MoMo avec leurs numéros), liens réseaux sociaux.
2. **Catégories** : 7 catégories sont déjà créées (Mode, Chaussures, Beauté, High-Tech, Accessoires, Maison, Produits locaux).
3. **Produits → Ajouter un produit** : nom, prix, stock, photos (redimensionnées automatiquement), tailles, couleurs, promotion programmée…

## Étape 7 — Alerte e-mail à chaque commande (recommandé)

Les nouvelles commandes apparaissent **instantanément** dans le tableau de bord (notification à l'écran). Pour recevoir aussi un **e-mail** :

1. Créez un compte sur **https://resend.com** avec l'adresse `issasidibe1321@gmail.com`.
2. *API Keys → Create API Key* → copiez-la.
3. Dans Netlify, ajoutez la variable `RESEND_API_KEY` → redéployez.

Sans domaine vérifié chez Resend, les e-mails partent de `onboarding@resend.dev` et ne peuvent être envoyés qu'à l'adresse du compte Resend, ce qui suffit pour vous alerter. Avec votre propre domaine (ex. `bmsstore.com`), vérifiez-le dans Resend puis ajoutez `NOTIFY_FROM` = `BM's STORE <commandes@bmsstore.com>`.

## Étape 8 — Vérifications avant le lancement

- [ ] Ajouter un produit au panier, changer la quantité, fermer le navigateur, revenir : le panier est conservé.
- [ ] Passer une commande test : un numéro `BM-…` s'affiche, la commande apparaît dans l'administration.
- [ ] Suivre la commande avec son numéro et le téléphone.
- [ ] Changer le statut (Confirmer → Expédiée → Livrée) et voir le suivi se mettre à jour.
- [ ] Annuler une commande test : le stock est rendu automatiquement.
- [ ] Créer un compte client, se connecter, se déconnecter, tester « Mot de passe oublié ».
- [ ] Ouvrir le site sur Android et iPhone.
- [ ] Supprimer les commandes de test : SQL Editor → `delete from public.orders where customer_name = 'Test';`

---

## Sécurité : ce qui est en place

- **Prix et stock calculés par le serveur** : le navigateur envoie seulement « quel produit, combien ». La base recalcule les prix (promotions comprises), vérifie le stock, la taille, la couleur et le moyen de paiement. Un client ne peut pas modifier un prix.
- **Row Level Security** sur toutes les tables : un client ne voit que ses propres commandes et adresses ; seuls les administrateurs voient tout et modifient le catalogue.
- **Suivi de commande** : il faut le numéro **et** le téléphone.
- **Clé secrète** (`service_role`) utilisée uniquement dans les fonctions Netlify, jamais envoyée au navigateur.
- **Mots de passe** gérés par Supabase Auth (chiffrés), réinitialisation par lien e-mail sécurisé.
- **Photos** : seuls les administrateurs peuvent en ajouter ou en supprimer (5 Mo max, JPEG/PNG/WebP).
- **En-têtes de sécurité** (CSP, HTTPS strict, anti-iframe) configurés dans `netlify.toml`.
- **Paiements** : aucun paiement n'est affiché comme confirmé sans validation manuelle dans l'administration.

## Bon à savoir

- **Offre gratuite Supabase** : un projet sans aucune visite pendant 7 jours est mis en pause (réactivation en un clic). Avec une boutique active, cela n'arrive pas. Pour des sauvegardes automatiques quotidiennes, passez au plan Pro.
- **Sauvegarde des commandes** : Administration → Commandes → *Exporter (CSV)*, s'ouvre dans Excel.
- **Nom de domaine** (ex. `bmsstore.com`) : Netlify → *Domain management → Add a domain*. Mettez ensuite à jour les URL de l'étape 2.
- **Google** : le plan du site est disponible à `/sitemap.xml` ; déclarez-le dans Google Search Console.
- **Le fichier `public/config.js` est généré automatiquement** à chaque mise en ligne : ne le créez pas à la main.
