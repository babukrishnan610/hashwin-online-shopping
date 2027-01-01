-- Hashwin Super Market: public product catalog + admin product access
-- Run once in Supabase SQL Editor. This exposes only customer-safe catalog fields.

create or replace function public.get_online_products()
returns table (
  id uuid,
  name_ta text,
  name_en text,
  unit text,
  selling_price numeric,
  is_available boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id, p.name_ta, p.name_en, p.unit, p.selling_price,
         (p.stock_qty > 0) as is_available
  from public.products p
  where p.is_active = true
  order by p.name_ta, p.name_en;
$$;

revoke all on function public.get_online_products() from public;
grant execute on function public.get_online_products() to anon, authenticated;

-- Product prices and stock can be managed only by signed-in staff.
grant select, insert, update on public.products to authenticated;
