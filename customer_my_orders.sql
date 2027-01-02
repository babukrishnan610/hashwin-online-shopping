-- Customer My Orders: list orders by the mobile number used at checkout.
-- Run this once in Supabase SQL Editor.
-- Returns only order summary and purchased items; no delivery address or private admin data.

create or replace function public.get_customer_orders_by_phone(p_phone text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_phone text;
  v_orders jsonb;
begin
  v_phone := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  if length(v_phone) < 10 then
    raise exception 'Enter the mobile number used for the order.';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', o.id,
      'customer_name', o.customer_name,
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
        from public.online_order_items i
        where i.order_id = o.id
      ), '[]'::jsonb)
    ) order by o.created_at desc
  ), '[]'::jsonb)
  into v_orders
  from public.online_orders o
  where regexp_replace(coalesce(o.phone,''), '[^0-9]', '', 'g') = v_phone;

  return v_orders;
end;
$$;

revoke all on function public.get_customer_orders_by_phone(text) from public;
grant execute on function public.get_customer_orders_by_phone(text) to anon, authenticated;
