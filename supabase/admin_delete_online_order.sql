-- Hashwin Super Market: admin-only deletion for online orders
-- Matches the existing admin.html RPC call:
-- adminClient.rpc('admin_delete_online_order', { p_order_id: id })
-- Run this once in Supabase Dashboard > SQL Editor.

create or replace function public.admin_delete_online_order(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_deleted integer;
begin
  if auth.uid() is null or not coalesce(public.is_admin(), false) then
    raise exception 'இந்தச் செயலை கடை Admin மட்டுமே செய்ய முடியும்'
      using errcode = '42501';
  end if;

  if p_order_id is null then
    raise exception 'சரியான Order ID வழங்கப்படவில்லை';
  end if;

  delete from public.online_orders
  where id = p_order_id;

  get diagnostics v_deleted = row_count;
  return v_deleted = 1;
end;
$$;

revoke all on function public.admin_delete_online_order(uuid) from public, anon;
grant execute on function public.admin_delete_online_order(uuid) to authenticated;
