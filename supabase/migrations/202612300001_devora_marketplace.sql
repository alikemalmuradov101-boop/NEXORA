create extension if not exists pgcrypto;
create schema if not exists private;

create or replace function public.devora_is_admin()
returns boolean language sql stable
as $$ select coalesce((auth.jwt()->'app_metadata'->>'role')='admin',false); $$;

create table if not exists public.marketplace_seller_profiles(
 user_id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null check(char_length(display_name) between 1 and 80),
 bio text not null default '' check(char_length(bio)<=1000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_products(
 id uuid primary key default gen_random_uuid(),
 seller_id uuid not null references auth.users(id) on delete cascade,
 title text not null check(char_length(title) between 3 and 90),
 description text not null check(char_length(description) between 10 and 3000),
 category text not null check(category in ('Telegram-боты','Исходный код','Сайты и шаблоны','Скрипты и утилиты','Услуги разработки')),
 price_kzt integer not null check(price_kzt between 100 and 10000000),
 tech_stack text check(tech_stack is null or char_length(tech_stack)<=160),
 license_name text not null check(char_length(license_name) between 2 and 160),
 file_path text,
 file_name text check(file_name is null or char_length(file_name)<=255),
 status text not null default 'pending' check(status in ('pending','approved','rejected','suspended')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists marketplace_products_public_idx on public.marketplace_products(status,created_at desc);
create index if not exists marketplace_products_seller_idx on public.marketplace_products(seller_id,created_at desc);

create table if not exists public.marketplace_orders(
 id uuid primary key default gen_random_uuid(),
 buyer_id uuid not null references auth.users(id) on delete restrict,
 seller_id uuid not null references auth.users(id) on delete restrict,
 product_id uuid not null references public.marketplace_products(id) on delete restrict,
 amount_kzt integer not null check(amount_kzt between 100 and 10000000),
 status text not null default 'awaiting_manual_payment' check(status in ('awaiting_manual_payment','paid','delivered','cancelled','refunded')),
 payment_method text not null default 'whatsapp_manual' check(payment_method='whatsapp_manual'),
 created_at timestamptz not null default now(),
 paid_at timestamptz
);
create index if not exists marketplace_orders_buyer_idx on public.marketplace_orders(buyer_id,created_at desc);
create index if not exists marketplace_orders_seller_idx on public.marketplace_orders(seller_id,created_at desc);

create table if not exists public.marketplace_reports(
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references auth.users(id) on delete cascade,
 product_id uuid not null references public.marketplace_products(id) on delete cascade,
 reason text not null check(char_length(reason) between 5 and 1000),
 status text not null default 'open' check(status in ('open','reviewing','resolved','dismissed')),
 created_at timestamptz not null default now()
);

create table if not exists public.marketplace_moderation_events(
 id uuid primary key default gen_random_uuid(),
 admin_id uuid not null references auth.users(id) on delete restrict,
 product_id uuid references public.marketplace_products(id) on delete set null,
 order_id uuid references public.marketplace_orders(id) on delete set null,
 action text not null check(char_length(action) between 2 and 80),
 note text check(note is null or char_length(note)<=1000),
 created_at timestamptz not null default now()
);

create or replace function private.devora_touch_updated_at()
returns trigger language plpgsql set search_path=''
as $$ begin new.updated_at=now(); return new; end; $$;
drop trigger if exists devora_seller_touch on public.marketplace_seller_profiles;
create trigger devora_seller_touch before update on public.marketplace_seller_profiles for each row execute function private.devora_touch_updated_at();
drop trigger if exists devora_products_touch on public.marketplace_products;
create trigger devora_products_touch before update on public.marketplace_products for each row execute function private.devora_touch_updated_at();

create or replace function private.devora_snapshot_order()
returns trigger language plpgsql set search_path=''
as $$
declare p record;
begin
 if auth.uid() is null or new.buyer_id<>auth.uid() then raise exception 'Invalid buyer'; end if;
 select seller_id,price_kzt into p from public.marketplace_products where id=new.product_id and status='approved';
 if not found then raise exception 'Product is not available'; end if;
 new.seller_id=p.seller_id;
 new.amount_kzt=p.price_kzt;
 new.status='awaiting_manual_payment';
 new.payment_method='whatsapp_manual';
 new.paid_at=null;
 return new;
end;
$$;
drop trigger if exists devora_order_snapshot on public.marketplace_orders;
create trigger devora_order_snapshot before insert on public.marketplace_orders for each row execute function private.devora_snapshot_order();

alter table public.marketplace_seller_profiles enable row level security;
alter table public.marketplace_products enable row level security;
alter table public.marketplace_orders enable row level security;
alter table public.marketplace_reports enable row level security;
alter table public.marketplace_moderation_events enable row level security;

drop policy if exists "Seller profiles public read" on public.marketplace_seller_profiles;
create policy "Seller profiles public read" on public.marketplace_seller_profiles for select to anon,authenticated using(true);
drop policy if exists "Seller profile insert own" on public.marketplace_seller_profiles;
create policy "Seller profile insert own" on public.marketplace_seller_profiles for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Seller profile update own" on public.marketplace_seller_profiles;
create policy "Seller profile update own" on public.marketplace_seller_profiles for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));

drop policy if exists "Approved products or own products" on public.marketplace_products;
create policy "Approved products or own products" on public.marketplace_products for select to anon,authenticated using(status='approved' or seller_id=(select auth.uid()) or public.devora_is_admin());
drop policy if exists "Seller insert pending products" on public.marketplace_products;
create policy "Seller insert pending products" on public.marketplace_products for insert to authenticated with check(seller_id=(select auth.uid()) and status='pending');
drop policy if exists "Seller edit own pending products" on public.marketplace_products;
create policy "Seller edit own pending products" on public.marketplace_products for update to authenticated using(seller_id=(select auth.uid()) and status='pending') with check(seller_id=(select auth.uid()) and status='pending');
drop policy if exists "Admin manage products" on public.marketplace_products;
create policy "Admin manage products" on public.marketplace_products for all to authenticated using(public.devora_is_admin()) with check(public.devora_is_admin());
drop policy if exists "Seller delete own pending products" on public.marketplace_products;
create policy "Seller delete own pending products" on public.marketplace_products for delete to authenticated using(seller_id=(select auth.uid()) and status='pending');

drop policy if exists "Buyer seller admin view orders" on public.marketplace_orders;
create policy "Buyer seller admin view orders" on public.marketplace_orders for select to authenticated using(buyer_id=(select auth.uid()) or seller_id=(select auth.uid()) or public.devora_is_admin());
drop policy if exists "Buyer create own orders" on public.marketplace_orders;
create policy "Buyer create own orders" on public.marketplace_orders for insert to authenticated with check(buyer_id=(select auth.uid()) and status='awaiting_manual_payment');
drop policy if exists "Admin update orders" on public.marketplace_orders;
create policy "Admin update orders" on public.marketplace_orders for update to authenticated using(public.devora_is_admin()) with check(public.devora_is_admin());

drop policy if exists "User report products" on public.marketplace_reports;
create policy "User report products" on public.marketplace_reports for insert to authenticated with check(reporter_id=(select auth.uid()));
drop policy if exists "User and admin view reports" on public.marketplace_reports;
create policy "User and admin view reports" on public.marketplace_reports for select to authenticated using(reporter_id=(select auth.uid()) or public.devora_is_admin());
drop policy if exists "Admin manage moderation events" on public.marketplace_moderation_events;
create policy "Admin manage moderation events" on public.marketplace_moderation_events for all to authenticated using(public.devora_is_admin()) with check(public.devora_is_admin());

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('devora-private','devora-private',false,26214400,array['application/zip','application/pdf','text/plain','text/markdown','application/json','text/javascript','application/javascript','text/x-python','text/html','text/css','application/sql','application/octet-stream'])
on conflict(id) do update set public=false,file_size_limit=26214400;

drop policy if exists "DEVORA seller upload own folder" on storage.objects;
create policy "DEVORA seller upload own folder" on storage.objects for insert to authenticated with check(bucket_id='devora-private' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "DEVORA seller read own file" on storage.objects;
create policy "DEVORA seller read own file" on storage.objects for select to authenticated using(bucket_id='devora-private' and ((storage.foldername(name))[1]=(select auth.uid())::text or public.devora_is_admin()));
drop policy if exists "DEVORA seller delete own file" on storage.objects;
create policy "DEVORA seller delete own file" on storage.objects for delete to authenticated using(bucket_id='devora-private' and ((storage.foldername(name))[1]=(select auth.uid())::text or public.devora_is_admin()));

grant select on public.marketplace_products,public.marketplace_seller_profiles to anon,authenticated;
grant insert,update,delete on public.marketplace_products to authenticated;
grant select,insert,update on public.marketplace_seller_profiles to authenticated;
grant select,insert,update on public.marketplace_orders to authenticated;
grant select,insert on public.marketplace_reports to authenticated;
grant select,insert on public.marketplace_moderation_events to authenticated;
