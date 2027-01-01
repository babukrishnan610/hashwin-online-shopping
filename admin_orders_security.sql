-- Hashwin Super Market: secure admin access to online orders
-- Run this in Supabase SQL Editor AFTER the existing online_orders setup.
-- Requires public.staff_profiles (from Hashwin_Supabase_Cloud_Setup.sql).

create or replace function public.admin_list_online_orders()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null or not exists (
    select 1 from public.staff_profiles
    where user_id = auth.uid() and role = 'admin'
  ) then
    raise exception 'Admin access required';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', o.id,
      'customer_name', o.customer_name,
      'phone', o.phone,
      'delivery_address', o.delivery_address,
      'payment_method', o.payment_method,
      'status', o.status,
      'total_amount', o.total_amount,
      'created_at', o.created_at,
      'items', coalesce((
        select jsonb_agg(jsonb_build_object(
          'product_name', i.product_name,
          'unit_price', i.unit_price,
          'quantity', i.quantity,
          'line_total', i.line_total
        ) order by i.id)
        from public.online_order_items i where i.order_id = o.id
      ), '[]'::jsonb)
    ) order by o.created_at desc
  ), '[]'::jsonb)
  into v_result
  from public.online_orders o;

  return v_result;
end;
$$;

create or replace function public.admin_update_online_order_status(
  p_order_id uuid,
  p_status text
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
    raise exception 'Admin access required';
  end if;

  if p_status not in ('Pending','Confirmed','Preparing','Out for delivery','Delivered','Cancelled') then
    raise exception 'Invalid order status';
  end if;

  update public.online_orders
  set status = p_status
  where id = p_order_id;

  if not found then
    raise exception 'Order not found';
  end if;

  return jsonb_build_object('success', true, 'order_id', p_order_id, 'status', p_status);
end;
$$;

revoke all on function public.admin_list_online_orders() from public, anon;
revoke all on function public.admin_update_online_order_status(uuid,text) from public, anon;
grant execute on function public.admin_list_online_orders() to authenticated;
grant execute on function public.admin_update_online_order_status(uuid,text) to authenticated;
