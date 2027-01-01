-- Customer order tracking + admin delivery estimate
-- Run once in Supabase SQL Editor.

alter table public.online_orders
  add column if not exists estimated_delivery_at timestamptz,
  add column if not exists customer_note text not null default '';

create or replace function public.get_customer_order(
  p_order_id uuid,
  p_phone text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_order jsonb;
begin
  select jsonb_build_object(
    'id', o.id,
    'customer_name', o.customer_name,
    'phone', o.phone,
    'delivery_address', o.delivery_address,
    'payment_method', o.payment_method,
    'status', o.status,
    'total_amount', o.total_amount,
    'created_at', o.created_at,
    'estimated_delivery_at', o.estimated_delivery_at,
    'customer_note', o.customer_note,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'product_name', i.product_name,
        'unit_price', i.unit_price,
        'quantity', i.quantity,
        'line_total', i.line_total
      ) order by i.id)
      from public.online_order_items i where i.order_id=o.id
    ), '[]'::jsonb)
  ) into v_order
  from public.online_orders o
  where o.id=p_order_id and regexp_replace(coalesce(o.phone,''),'[^0-9]','','g')
    = regexp_replace(coalesce(p_phone,''),'[^0-9]','','g');
  if v_order is null then
    raise exception 'Order not found. Check Order ID and mobile number.';
  end if;
  return v_order;
end;
$$;

create or replace function public.admin_set_order_delivery(
  p_order_id uuid,
  p_status text,
  p_estimated_delivery_at timestamptz,
  p_customer_note text default ''
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.staff_profiles
    where user_id=auth.uid() and role='admin'
  ) then raise exception 'Admin access required'; end if;

  if p_status not in ('Pending','Confirmed','Preparing','Out for delivery','Delivered','Cancelled') then
    raise exception 'Invalid order status';
  end if;

  update public.online_orders
  set status=p_status,
      estimated_delivery_at=p_estimated_delivery_at,
      customer_note=left(coalesce(p_customer_note,''),500)
  where id=p_order_id;
  if not found then raise exception 'Order not found'; end if;
  return jsonb_build_object('success',true,'order_id',p_order_id);
end;
$$;

-- Keep the existing admin list RPC but include the new delivery fields.
create or replace function public.admin_list_online_orders()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_result jsonb;
begin
  if auth.uid() is null or not exists (
    select 1 from public.staff_profiles
    where user_id=auth.uid() and role='admin'
  ) then raise exception 'Admin access required'; end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id',o.id,'customer_name',o.customer_name,'phone',o.phone,
    'delivery_address',o.delivery_address,'payment_method',o.payment_method,
    'status',o.status,'total_amount',o.total_amount,'created_at',o.created_at,
    'estimated_delivery_at',o.estimated_delivery_at,'customer_note',o.customer_note,
    'items',coalesce((
      select jsonb_agg(jsonb_build_object(
        'product_name',i.product_name,'unit_price',i.unit_price,
        'quantity',i.quantity,'line_total',i.line_total
      ) order by i.id)
      from public.online_order_items i where i.order_id=o.id
    ),'[]'::jsonb)
  ) order by o.created_at desc),'[]'::jsonb)
  into v_result from public.online_orders o;
  return v_result;
end;
$$;

revoke all on function public.get_customer_order(uuid,text) from public;
grant execute on function public.get_customer_order(uuid,text) to anon, authenticated;
revoke all on function public.admin_set_order_delivery(uuid,text,timestamptz,text) from public, anon;
grant execute on function public.admin_set_order_delivery(uuid,text,timestamptz,text) to authenticated;
revoke all on function public.admin_list_online_orders() from public, anon;
grant execute on function public.admin_list_online_orders() to authenticated;
