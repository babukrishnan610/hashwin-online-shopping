-- Hashwin Super Market: editable public shop profile
create table if not exists public.shop_profile (
  id boolean primary key default true check (id = true),
  store_name text not null default 'Hashwin Super Market',
  address text not null default 'Manali Newtown, Phase 2, 5th Block, Chennai',
  phone_primary text not null default '9551779607',
  phone_secondary text not null default '8667443284',
  updated_at timestamptz not null default now()
);
insert into public.shop_profile (id) values (true) on conflict (id) do nothing;
alter table public.shop_profile enable row level security;
revoke all on public.shop_profile from anon, authenticated;

create or replace function public.get_shop_profile()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'store_name', store_name,
    'address', address,
    'phone_primary', phone_primary,
    'phone_secondary', phone_secondary
  )
  from public.shop_profile where id = true;
$$;

create or replace function public.admin_update_shop_profile(
  p_store_name text,
  p_address text,
  p_phone_primary text,
  p_phone_secondary text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.staff_profiles
    where user_id = auth.uid() and role = 'admin'
  ) then
    raise exception 'நிர்வாகி அனுமதி தேவை';
  end if;
  if p_store_name is null or length(trim(p_store_name)) not between 2 and 120 then
    raise exception 'கடைப் பெயரை சரியாக உள்ளிடுங்கள்';
  end if;
  if p_address is null or length(trim(p_address)) not between 5 and 600 then
    raise exception 'கடை முகவரியை சரியாக உள்ளிடுங்கள்';
  end if;
  if coalesce(trim(p_phone_primary),'') !~ '^[0-9+() -]{8,20}$'
     or (coalesce(trim(p_phone_secondary),'') <> '' and trim(p_phone_secondary) !~ '^[0-9+() -]{8,20}$') then
    raise exception 'மொபைல் எண்களைச் சரிபார்க்கவும்';
  end if;
  update public.shop_profile
  set store_name=trim(p_store_name),
      address=trim(p_address),
      phone_primary=trim(p_phone_primary),
      phone_secondary=trim(coalesce(p_phone_secondary,'')),
      updated_at=now()
  where id=true;
  return public.get_shop_profile();
end;
$$;

revoke all on function public.get_shop_profile() from public;
grant execute on function public.get_shop_profile() to anon, authenticated;
revoke all on function public.admin_update_shop_profile(text,text,text,text) from public, anon;
grant execute on function public.admin_update_shop_profile(text,text,text,text) to authenticated;
