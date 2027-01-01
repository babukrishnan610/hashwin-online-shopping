-- Hashwin Super Market: safely delete completed orders from Admin
-- Run in Supabase SQL Editor. Only authenticated staff admins can execute.
create or replace function public.admin_delete_online_order(p_order_id uuid)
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
    raise exception 'Admin access required';
  end if;

  if not exists (
    select 1 from public.online_orders
    where id = p_order_id and status in ('Delivered','Cancelled')
  ) then
    raise exception 'Only Delivered or Cancelled orders can be deleted';
  end if;

  delete from public.online_order_items where order_id = p_order_id;
  delete from public.online_orders where id = p_order_id;

  return jsonb_build_object('success', true, 'order_id', p_order_id);
end;
$$;

revoke all on function public.admin_delete_online_order(uuid) from public, anon;
grant execute on function public.admin_delete_online_order(uuid) to authenticated;
