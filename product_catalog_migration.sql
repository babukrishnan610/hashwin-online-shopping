-- Hashwin Super Market: align product catalog with the existing products table.
-- Safe migration: adds missing catalog fields; preserves existing products and orders.
alter table public.products
  add column if not exists name_ta text,
  add column if not exists name_en text,
  add column if not exists unit text not null default 'pcs',
  add column if not exists selling_price numeric(12,2) not null default 0,
  add column if not exists stock_qty numeric(12,3) not null default 0,
  add column if not exists sku text;

update public.products
set name_ta = coalesce(nullif(name_ta, ''), name),
    name_en = coalesce(nullif(name_en, ''), name),
    unit = coalesce(nullif(unit, ''), 'pcs')
where name_ta is null or name_en is null or unit is null or unit = '';

create or replace function public.get_online_products()
returns table (
  id uuid,
  name_ta text,
  name_en text,
  unit text,
  selling_price numeric,
  is_available boolean,
  image_url text,
  description text
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id,
         coalesce(nullif(p.name_ta, ''), p.name) as name_ta,
         coalesce(nullif(p.name_en, ''), p.name) as name_en,
         p.unit,
         p.selling_price,
         (p.stock_qty > 0) as is_available,
         p.image_url,
         p.description
  from public.products p
  where p.is_active = true
  order by coalesce(nullif(p.name_ta, ''), p.name);
$$;

revoke all on function public.get_online_products() from public;
grant execute on function public.get_online_products() to anon, authenticated;
grant select, insert, update on public.products to authenticated;
