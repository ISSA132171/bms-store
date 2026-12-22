-- =====================================================================
--  BM's STORE — schéma de base de données Supabase
--  À exécuter UNE FOIS dans Supabase > SQL Editor > New query > Run.
--  Le script peut être relancé sans risque (il ne supprime aucune donnée).
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- 1. Paramètres de la boutique (une seule ligne, modifiable par l'admin)
-- ---------------------------------------------------------------------
create table if not exists public.settings (
  id           int primary key default 1 check (id = 1),
  phone        text not null default '+224 620 323 372',
  whatsapp     text not null default '224620323372',
  email        text not null default 'issasidibe1321@gmail.com',
  wa_message   text not null default 'Bonjour BM''s STORE, je souhaite obtenir des informations sur vos produits et passer une commande.',
  fee_conakry  int  not null default 0 check (fee_conakry >= 0),
  fee_other    int  not null default 0 check (fee_other >= 0),
  pay_cod      boolean not null default true,
  pay_om       boolean not null default false,
  om_number    text not null default '',
  pay_momo     boolean not null default false,
  momo_number  text not null default '',
  facebook     text not null default '',
  instagram    text not null default '',
  tiktok       text not null default '',
  updated_at   timestamptz not null default now()
);
insert into public.settings (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2. Profils (clients et administrateurs)
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  full_name  text not null default '',
  phone      text not null default '',
  email      text not null default '',
  role       text not null default 'customer' check (role in ('customer', 'admin')),
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, phone, email)
  values (new.id,
          coalesce(new.raw_user_meta_data ->> 'full_name', ''),
          coalesce(new.raw_user_meta_data ->> 'phone', ''),
          coalesce(new.email, ''))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- Un client ne peut jamais se donner le rôle admin lui-même.
-- (pas de security definer ici : current_user doit rester l'appelant)
create or replace function public.protect_role()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.role is distinct from old.role
     and current_user in ('anon', 'authenticated')
     and not public.is_admin() then
    raise exception 'Modification du rôle non autorisée';
  end if;
  return new;
end $$;
drop trigger if exists profiles_protect_role on public.profiles;
create trigger profiles_protect_role before update on public.profiles
  for each row execute function public.protect_role();

-- ---------------------------------------------------------------------
-- 3. Catalogue
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  id       text primary key,
  name     text not null,
  position int  not null default 0
);

create table if not exists public.products (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(name) between 2 and 120),
  category_id text references public.categories (id) on update cascade on delete restrict,
  short_desc  text not null default '',
  description text not null default '',
  price       int  not null check (price > 0),
  stock       int  not null default 0 check (stock >= 0),
  sizes       text[] not null default '{}',
  colors      text[] not null default '{}',
  specs       jsonb  not null default '[]',
  images      text[] not null default '{}',
  active      boolean not null default true,
  promo_price int,
  promo_start date,
  promo_end   date,
  sold        int not null default 0 check (sold >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint promo_valid check (promo_price is null or (promo_price > 0 and promo_price < price)),
  constraint promo_dates check (promo_start is null or promo_end is null or promo_end >= promo_start)
);
create index if not exists products_category_idx on public.products (category_id);
create index if not exists products_created_idx on public.products (created_at desc);

-- Prix réellement facturé (promotion active à la date du jour, heure de Conakry = UTC)
create or replace function public.effective_price(p public.products)
returns int language sql stable as $$
  select case
    when p.promo_price is not null
     and (p.promo_start is null or p.promo_start <= (now() at time zone 'Africa/Conakry')::date)
     and (p.promo_end   is null or p.promo_end   >= (now() at time zone 'Africa/Conakry')::date)
    then p.promo_price else p.price end;
$$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists products_touch on public.products;
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 4. Espace client : adresses et favoris
-- ---------------------------------------------------------------------
create table if not exists public.addresses (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  city       text not null,
  quartier   text not null,
  address    text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.favorites (
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

-- ---------------------------------------------------------------------
-- 5. Commandes
-- ---------------------------------------------------------------------
create table if not exists public.orders (
  id             uuid primary key default gen_random_uuid(),
  order_no       text not null unique,
  user_id        uuid references auth.users (id) on delete set null,
  status         text not null default 'En attente'
                 check (status in ('En attente', 'Confirmée', 'Expédiée', 'Livrée', 'Annulée')),
  payment_method text not null check (payment_method in ('cod', 'om', 'momo')),
  payment_status text not null default 'Non vérifié' check (payment_status in ('Non vérifié', 'Vérifié')),
  customer_name  text not null,
  customer_phone text not null,
  customer_email text not null default '',
  city           text not null,
  quartier       text not null,
  address        text not null,
  notes          text not null default '',
  subtotal       int not null,
  delivery_fee   int not null default 0,
  fee_pending    boolean not null default true,
  total          int not null,
  notified_at    timestamptz,
  created_at     timestamptz not null default now()
);
create index if not exists orders_created_idx on public.orders (created_at desc);
create index if not exists orders_user_idx on public.orders (user_id);

create table if not exists public.order_items (
  id         bigserial primary key,
  order_id   uuid not null references public.orders (id) on delete cascade,
  product_id uuid references public.products (id) on delete set null,
  name       text not null,
  size       text not null default '',
  color      text not null default '',
  qty        int  not null check (qty > 0),
  unit_price int  not null check (unit_price > 0)
);
create index if not exists order_items_order_idx on public.order_items (order_id);

create table if not exists public.order_events (
  id         bigserial primary key,
  order_id   uuid not null references public.orders (id) on delete cascade,
  status     text not null,
  created_at timestamptz not null default now()
);
create index if not exists order_events_order_idx on public.order_events (order_id);

-- ---------------------------------------------------------------------
-- 6. Avis clients (publiés seulement après validation)
-- ---------------------------------------------------------------------
create table if not exists public.reviews (
  id         uuid primary key default gen_random_uuid(),
  product_id uuid references public.products (id) on delete cascade,
  user_id    uuid default auth.uid() references auth.users (id) on delete set null,
  name       text not null check (length(name) between 2 and 40),
  rating     int  not null check (rating between 1 and 5),
  comment    text not null check (length(comment) between 5 and 600),
  status     text not null default 'pending' check (status in ('pending', 'approved')),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 7. Fonctions de commande (s'exécutent côté serveur : prix et stock
--    sont recalculés en base, le navigateur ne peut pas les falsifier)
-- ---------------------------------------------------------------------
create or replace function public.place_order(p_customer jsonb, p_items jsonb, p_payment text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s        public.settings;
  v_phone  text;
  v_name   text  := btrim(coalesce(p_customer ->> 'name', ''));
  v_city   text  := btrim(coalesce(p_customer ->> 'city', ''));
  v_quart  text  := btrim(coalesce(p_customer ->> 'quartier', ''));
  v_addr   text  := btrim(coalesce(p_customer ->> 'address', ''));
  v_email  text  := btrim(coalesce(p_customer ->> 'email', ''));
  v_notes  text  := left(btrim(coalesce(p_customer ->> 'notes', '')), 500);
  v_order  uuid;
  v_no     text;
  v_sub    int := 0;
  v_fee    int;
  it       jsonb;
  p        public.products;
  v_qty    int;
  v_size   text;
  v_color  text;
  v_price  int;
begin
  select * into s from public.settings where id = 1;

  -- Validation des coordonnées
  v_phone := regexp_replace(coalesce(p_customer ->> 'phone', ''), '[^0-9]', '', 'g');
  v_phone := regexp_replace(v_phone, '^(00)?224', '');
  if v_phone !~ '^6[0-9]{8}$' then raise exception 'Numéro de téléphone guinéen invalide'; end if;
  if length(v_name) < 3 or length(v_name) > 80 then raise exception 'Nom complet invalide'; end if;
  if v_city = '' or v_quart = '' or length(v_addr) < 4 then raise exception 'Adresse de livraison incomplète'; end if;
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Adresse e-mail invalide'; end if;

  -- Moyen de paiement réellement activé
  if not ((p_payment = 'cod' and s.pay_cod) or (p_payment = 'om' and s.pay_om) or (p_payment = 'momo' and s.pay_momo)) then
    raise exception 'Moyen de paiement indisponible';
  end if;

  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 50 then
    raise exception 'Panier invalide';
  end if;

  -- Numéro de commande unique
  loop
    v_no := 'BM-' || to_char(now() at time zone 'Africa/Conakry', 'YYMMDD') || '-' || upper(substr(md5(gen_random_uuid()::text), 1, 5));
    exit when not exists (select 1 from public.orders where order_no = v_no);
  end loop;

  v_fee := case when v_city ilike 'conakry' then s.fee_conakry else s.fee_other end;

  insert into public.orders (order_no, user_id, payment_method, customer_name, customer_phone, customer_email,
                             city, quartier, address, notes, subtotal, delivery_fee, fee_pending, total)
  values (v_no, auth.uid(), p_payment, v_name, '+224' || v_phone, v_email,
          v_city, v_quart, v_addr, v_notes, 0, coalesce(v_fee, 0), coalesce(v_fee, 0) = 0, 0)
  returning id into v_order;

  for it in select * from jsonb_array_elements(p_items) loop
    v_qty   := (it ->> 'qty')::int;
    v_size  := coalesce(it ->> 'size', '');
    v_color := coalesce(it ->> 'color', '');
    if v_qty is null or v_qty < 1 or v_qty > 100 then raise exception 'Quantité invalide'; end if;

    select * into p from public.products where id = (it ->> 'id')::uuid and active for update;
    if not found then raise exception 'Un produit du panier n''est plus disponible'; end if;
    if p.stock < v_qty then raise exception 'Stock insuffisant pour « % » (% disponible)', p.name, p.stock; end if;
    if cardinality(p.sizes)  > 0 and not (v_size  = any (p.sizes))  then raise exception 'Taille invalide pour « % »', p.name; end if;
    if cardinality(p.colors) > 0 and not (v_color = any (p.colors)) then raise exception 'Couleur invalide pour « % »', p.name; end if;

    v_price := public.effective_price(p);
    insert into public.order_items (order_id, product_id, name, size, color, qty, unit_price)
    values (v_order, p.id, p.name, v_size, v_color, v_qty, v_price);
    update public.products set stock = stock - v_qty, sold = sold + v_qty where id = p.id;
    v_sub := v_sub + v_price * v_qty;
  end loop;

  update public.orders set subtotal = v_sub, total = v_sub + delivery_fee where id = v_order;
  insert into public.order_events (order_id, status) values (v_order, 'En attente');

  return jsonb_build_object('order_no', v_no, 'phone', '+224' || v_phone);
end $$;

-- Suivi public : numéro de commande + téléphone obligatoires
create or replace function public.track_order(p_no text, p_phone text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o public.orders; v_phone text;
begin
  v_phone := right(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), 9);
  if length(v_phone) <> 9 then return null; end if;
  select * into o from public.orders where order_no = upper(btrim(p_no)) and right(customer_phone, 9) = v_phone;
  if not found then return null; end if;
  return to_jsonb(o) - 'user_id' - 'notified_at'
    || jsonb_build_object(
      'items',  coalesce((select jsonb_agg(to_jsonb(i) - 'order_id' order by i.id) from public.order_items i where i.order_id = o.id), '[]'),
      'events', coalesce((select jsonb_agg(jsonb_build_object('status', e.status, 'created_at', e.created_at) order by e.id) from public.order_events e where e.order_id = o.id), '[]'));
end $$;

-- Changement de statut par l'administrateur (restitue le stock en cas d'annulation)
create or replace function public.admin_set_status(p_order uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  if not public.is_admin() then raise exception 'Accès refusé'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Commande introuvable'; end if;
  if not (
       (o.status = 'En attente' and p_status in ('Confirmée', 'Annulée'))
    or (o.status = 'Confirmée'  and p_status in ('Expédiée', 'Annulée'))
    or (o.status = 'Expédiée'   and p_status in ('Livrée', 'Annulée'))
  ) then raise exception 'Changement de statut impossible : % → %', o.status, p_status; end if;

  if p_status = 'Annulée' then
    update public.products pr set stock = pr.stock + i.qty, sold = greatest(0, pr.sold - i.qty)
      from (select product_id, sum(qty)::int as qty from public.order_items where order_id = o.id group by product_id) i
      where i.product_id = pr.id;
  end if;

  update public.orders set status = p_status,
    payment_status = case when p_status = 'Livrée' and payment_method = 'cod' then 'Vérifié' else payment_status end
  where id = o.id;
  insert into public.order_events (order_id, status) values (o.id, p_status);
end $$;

-- Frais de livraison fixés par l'administrateur après coup
create or replace function public.admin_set_fee(p_order uuid, p_fee int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Accès refusé'; end if;
  if p_fee < 0 then raise exception 'Montant invalide'; end if;
  update public.orders set delivery_fee = p_fee, fee_pending = false, total = subtotal + p_fee where id = p_order;
end $$;

revoke all on function public.place_order(jsonb, jsonb, text) from public;
revoke all on function public.track_order(text, text) from public;
revoke all on function public.admin_set_status(uuid, text) from public;
revoke all on function public.admin_set_fee(uuid, int) from public;
grant execute on function public.place_order(jsonb, jsonb, text) to anon, authenticated;
grant execute on function public.track_order(text, text) to anon, authenticated;
grant execute on function public.admin_set_status(uuid, text) to authenticated;
grant execute on function public.admin_set_fee(uuid, int) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Sécurité : Row Level Security (RLS) sur toutes les tables
-- ---------------------------------------------------------------------
alter table public.settings     enable row level security;
alter table public.profiles     enable row level security;
alter table public.categories   enable row level security;
alter table public.products     enable row level security;
alter table public.addresses    enable row level security;
alter table public.favorites    enable row level security;
alter table public.orders       enable row level security;
alter table public.order_items  enable row level security;
alter table public.order_events enable row level security;
alter table public.reviews      enable row level security;

do $$ declare r record; begin
  for r in select policyname, tablename from pg_policies where schemaname = 'public'
    and tablename in ('settings','profiles','categories','products','addresses','favorites','orders','order_items','order_events','reviews')
  loop execute format('drop policy %I on public.%I', r.policyname, r.tablename); end loop;
end $$;

-- Paramètres : lecture publique, modification admin
create policy settings_read  on public.settings for select using (true);
create policy settings_admin on public.settings for update using (public.is_admin()) with check (public.is_admin());

-- Profils : chacun le sien, l'admin voit tout
create policy profiles_read   on public.profiles for select using (id = auth.uid() or public.is_admin());
create policy profiles_update on public.profiles for update using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Catalogue : lecture publique des produits actifs, gestion admin
create policy categories_read  on public.categories for select using (true);
create policy categories_admin on public.categories for all using (public.is_admin()) with check (public.is_admin());
create policy products_read    on public.products for select using (active or public.is_admin());
create policy products_admin   on public.products for all using (public.is_admin()) with check (public.is_admin());

-- Adresses et favoris : propriétaire uniquement (l'admin peut lire les adresses)
create policy addresses_own   on public.addresses for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy addresses_admin on public.addresses for select using (public.is_admin());
create policy favorites_own   on public.favorites for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Commandes : création uniquement via place_order ; lecture par le client propriétaire ou l'admin
create policy orders_read   on public.orders for select using (user_id = auth.uid() or public.is_admin());
create policy orders_admin  on public.orders for update using (public.is_admin()) with check (public.is_admin());
create policy items_read    on public.order_items for select using (exists (select 1 from public.orders o where o.id = order_id and (o.user_id = auth.uid() or public.is_admin())));
create policy events_read   on public.order_events for select using (exists (select 1 from public.orders o where o.id = order_id and (o.user_id = auth.uid() or public.is_admin())));

-- Avis : tout le monde peut proposer un avis (en attente), seuls les avis validés sont publics
create policy reviews_read   on public.reviews for select using (status = 'approved' or public.is_admin());
create policy reviews_insert on public.reviews for insert with check (status = 'pending' and (user_id is null or user_id = auth.uid()));
create policy reviews_admin  on public.reviews for update using (public.is_admin()) with check (public.is_admin());
create policy reviews_delete on public.reviews for delete using (public.is_admin());

-- Seul l'admin peut changer le statut de paiement ; le reste passe par les fonctions ci-dessus
revoke all on all tables in schema public from anon, authenticated;
grant usage on schema public to anon, authenticated, service_role;
grant select on public.settings, public.categories, public.products, public.reviews to anon, authenticated;
grant insert on public.reviews to anon, authenticated;
grant update, delete on public.reviews to authenticated;
grant update on public.settings to authenticated;
grant select, update on public.profiles to authenticated;
grant insert, update, delete on public.categories, public.products to authenticated;
grant select, insert, update, delete on public.addresses, public.favorites to authenticated;
grant select on public.orders, public.order_items, public.order_events to authenticated;
grant update (payment_status) on public.orders to authenticated;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;

-- ---------------------------------------------------------------------
-- 9. Stockage des photos produits (bucket public en lecture, écriture admin)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('products', 'products', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists "products images admin insert" on storage.objects;
drop policy if exists "products images admin update" on storage.objects;
drop policy if exists "products images admin delete" on storage.objects;
create policy "products images admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'products' and public.is_admin());
create policy "products images admin update" on storage.objects for update to authenticated
  using (bucket_id = 'products' and public.is_admin());
create policy "products images admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'products' and public.is_admin());

-- ---------------------------------------------------------------------
-- 10. Temps réel : nouvelles commandes visibles instantanément par l'admin
-- ---------------------------------------------------------------------
do $$ begin
  alter publication supabase_realtime add table public.orders;
exception when duplicate_object or undefined_object then null;
end $$;

-- ---------------------------------------------------------------------
-- 11. Catégories de départ
-- ---------------------------------------------------------------------
insert into public.categories (id, name, position) values
  ('mode', 'Mode', 1), ('chaussures', 'Chaussures', 2), ('beaute', 'Beauté', 3),
  ('high-tech', 'High-Tech', 4), ('accessoires', 'Accessoires', 5), ('maison', 'Maison', 6),
  ('locaux', 'Produits locaux', 7)
on conflict (id) do nothing;
