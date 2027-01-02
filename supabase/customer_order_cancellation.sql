-- Customer order cancellation before dispatch for Hashwin Super Market.
-- Run this file in Supabase SQL Editor.

CREATE OR REPLACE FUNCTION public.customer_cancel_online_order(
  p_order_id uuid,
  p_phone text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_phone text;
  v_order public.online_orders%ROWTYPE;
  v_remaining_subtotal numeric(12,2);
  v_remaining_count integer;
BEGIN
  v_phone := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  IF length(v_phone) < 10 THEN
    RAISE EXCEPTION 'Enter the same valid mobile number used for this order.';
  END IF;

  -- Use the same lock order as the order-placement trigger.
  PERFORM pg_advisory_xact_lock(hashtext(v_phone));

  SELECT * INTO v_order
  FROM public.online_orders
  WHERE id = p_order_id
    AND regexp_replace(coalesce(phone,''), '[^0-9]', '', 'g') = v_phone
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found. Check the order ID and mobile number.';
  END IF;

  IF v_order.status NOT IN ('Pending','Confirmed','Preparing') THEN
    RAISE EXCEPTION 'This order can no longer be cancelled. It has already moved to Out for Delivery or a later status.';
  END IF;

  UPDATE public.online_orders
     SET status = 'Cancelled'
   WHERE id = p_order_id;

  -- Recalculate the one delivery fee for the customer's remaining same-day,
  -- undelivered orders. Cancelled orders are excluded from the delivery batch.
  SELECT
    coalesce(sum(greatest(0, o.total_amount - coalesce(o.delivery_charge,0))),0),
    count(*)
  INTO v_remaining_subtotal, v_remaining_count
  FROM public.online_orders o
  WHERE regexp_replace(coalesce(o.phone,''), '[^0-9]', '', 'g') = v_phone
    AND o.created_at::date = current_date
    AND o.status NOT IN ('Delivered','Cancelled');

  IF v_remaining_count > 0 THEN
    WITH ranked AS (
      SELECT id, coalesce(delivery_charge,0) AS old_fee,
             CASE
               WHEN v_remaining_subtotal < 1000
                AND row_number() OVER (ORDER BY created_at, id) = 1
               THEN 10::numeric
               ELSE 0::numeric
             END AS new_fee
      FROM public.online_orders
      WHERE regexp_replace(coalesce(phone,''), '[^0-9]', '', 'g') = v_phone
        AND created_at::date = current_date
        AND status NOT IN ('Delivered','Cancelled')
    )
    UPDATE public.online_orders o
       SET total_amount = greatest(0, o.total_amount - ranked.old_fee + ranked.new_fee),
           delivery_charge = ranked.new_fee
      FROM ranked
     WHERE o.id = ranked.id;
  END IF;

  RETURN jsonb_build_object('success', true, 'status', 'Cancelled');
END;
$$;

REVOKE ALL ON FUNCTION public.customer_cancel_online_order(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.customer_cancel_online_order(uuid, text) TO anon, authenticated;
