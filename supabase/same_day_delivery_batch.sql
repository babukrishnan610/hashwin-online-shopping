-- Same-day pending delivery batching for Hashwin Super Market.
-- Run this file in Supabase SQL Editor.
-- Orders from the same mobile number, on the same date, are treated as one delivery batch
-- until an order is Delivered or Cancelled. Only one ₹10 fee is charged below ₹1,000.
-- When the batch subtotal reaches ₹1,000, all pending orders in that batch become free delivery.

CREATE OR REPLACE FUNCTION public.apply_online_order_delivery_rules()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_phone text;
  v_existing_subtotal numeric(12,2);
  v_existing_count integer;
  v_batch_subtotal numeric(12,2);\n  v_new_subtotal numeric(12,2);
BEGIN
  v_phone := regexp_replace(coalesce(NEW.phone,''), '[^0-9]', '', 'g');
  IF length(v_phone) < 10 THEN
    RAISE EXCEPTION 'Enter a valid mobile number.';
  END IF;

  IF coalesce(NEW.total_amount,0) < 300 THEN
    RAISE EXCEPTION 'Minimum order amount is Rs. 300. Please add more items.';
  END IF;

  -- Serialize orders for the same phone to prevent duplicate delivery fees.
  PERFORM pg_advisory_xact_lock(hashtext(v_phone));

  SELECT
    coalesce(sum(greatest(0, o.total_amount - coalesce(o.delivery_charge,0))),0),
    count(*)
  INTO v_existing_subtotal, v_existing_count
  FROM public.online_orders o
  WHERE regexp_replace(coalesce(o.phone,''), '[^0-9]', '', 'g') = v_phone
    AND o.created_at::date = current_date
    AND o.status NOT IN ('Delivered','Cancelled');

  -- The order RPC may already include a delivery fee in total_amount.\n  -- Remove it before applying the single authoritative delivery charge.\n  v_new_subtotal := greatest(0, coalesce(NEW.total_amount,0) - coalesce(NEW.delivery_charge,0));\n  v_batch_subtotal := v_existing_subtotal + v_new_subtotal;

  IF v_existing_count = 0 AND v_batch_subtotal < 1000 THEN
    NEW.delivery_charge := 10;
  ELSE
    NEW.delivery_charge := 0;
  END IF;

  -- If this new order takes the undelivered batch to ₹1,000,
  -- remove the fee already attached to earlier orders in this batch.
  IF v_batch_subtotal >= 1000 AND v_existing_count > 0 THEN
    UPDATE public.online_orders o
       SET total_amount = greatest(0, o.total_amount - coalesce(o.delivery_charge,0)),
           delivery_charge = 0
     WHERE regexp_replace(coalesce(o.phone,''), '[^0-9]', '', 'g') = v_phone
       AND o.created_at::date = current_date
       AND o.status NOT IN ('Delivered','Cancelled')
       AND coalesce(o.delivery_charge,0) > 0;
  END IF;

  NEW.total_amount := v_new_subtotal + NEW.delivery_charge;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_online_order_delivery_rules ON public.online_orders;
CREATE TRIGGER trg_online_order_delivery_rules
BEFORE INSERT ON public.online_orders
FOR EACH ROW
EXECUTE FUNCTION public.apply_online_order_delivery_rules();

CREATE OR REPLACE FUNCTION public.get_customer_delivery_batch_summary(
  p_phone text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_phone text;
  v_subtotal numeric(12,2);
  v_count integer;
BEGIN
  v_phone := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  IF length(v_phone) < 10 THEN
    RAISE EXCEPTION 'Enter a valid mobile number.';
  END IF;

  SELECT
    coalesce(sum(greatest(0, o.total_amount - coalesce(o.delivery_charge,0))),0),
    count(*)
  INTO v_subtotal, v_count
  FROM public.online_orders o
  WHERE regexp_replace(coalesce(o.phone,''), '[^0-9]', '', 'g') = v_phone
    AND o.created_at::date = current_date
    AND o.status NOT IN ('Delivered','Cancelled');

  RETURN jsonb_build_object(
    'existing_subtotal', v_subtotal,
    'existing_order_count', v_count
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_customer_delivery_batch_summary(text) FROM public;
GRANT EXECUTE ON FUNCTION public.get_customer_delivery_batch_summary(text) TO anon, authenticated;
