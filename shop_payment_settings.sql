-- Run once in Supabase SQL Editor.
create table if not exists public.shop_payment_settings (
  id boolean primary key default true check (id = true),
  upi_enabled boolean not null default false,
  upi_id text not null default '',
  payee_name text not null default 'Hashwin Super Market',
  updated_at timestamptz not null default now()
);
insert into public.shop_payment_settings(id) values (true)
on conflict (id) do nothing;

alter table public.shop_payment_settings enable row level security;
revoke all on public.shop_payment_settings from anon, authenticated;

create or replace function public.get_shop_payment_settings()
returns jsonb language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'upi_enabled', coalesce(s.upi_enabled,false),
    'upi_id', coalesce(s.upi_id,''),
    'payee_name', coalesce(s.payee_name,'Hashwin Super Market')
  )
  from public.shop_payment_settings s where s.id = true;
$$;

create or replace function public.admin_update_shop_payment_settings(
  p_upi_enabled boolean, p_upi_id text, p_payee_name text
) returns jsonb language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.staff_profiles
    where user_id = auth.uid() and role = 'admin'
  ) then raise exception 'Admin access required'; end if;

  if coalesce(p_upi_enabled,false) and (
    nullif(trim(coalesce(p_upi_id,'')),'') is null
    or trim(p_upi_id) !~ '^[A-Za-z0-9._-]+@[A-Za-z0-9.-]+$'
  ) then raise exception 'Enter a valid UPI ID'; end if;

  insert into public.shop_payment_settings(id,upi_enabled,upi_id,payee_name,updated_at)
  values (true,coalesce(p_upi_enabled,false),trim(coalesce(p_upi_id,'')),
    coalesce(nullif(trim(p_payee_name),''),'Hashwin Super Market'),now())
  on conflict (id) do update set
    upi_enabled=excluded.upi_enabled, upi_id=excluded.upi_id,
    payee_name=excluded.payee_name, updated_at=now();
  return jsonb_build_object('success',true);
end;
$$;

revoke all on function public.get_shop_payment_settings() from public;
grant execute on function public.get_shop_payment_settings() to anon, authenticated;
revoke all on function public.admin_update_shop_payment_settings(boolean,text,text) from public, anon;
grant execute on function public.admin_update_shop_payment_settings(boolean,text,text) to authenticated;
