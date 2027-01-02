-- Hashwin Super Market: minimum order and delivery fee rules
-- Run this in Supabase SQL Editor.
-- Assumes place_online_order inserts online_orders.total_amount as the item subtotal.

ALTER TABLE public.online_orders
  ADD COLUMN IF NOT EXISTS delivery_charge NUMERIC(12,2) NOT NULL DEFAULT 0;

CREATE OR REPLACE FUNCTION public.apply_online_order_delivery_rules()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_subtotal NUMERIC(12,2);
BEGIN
  v_subtotal := COALESCE(NEW.total_amount, 0);

  IF v_subtotal < 300 THEN
    RAISE EXCEPTION 'Minimum order amount is Rs. 300. Please add more items.';
  END IF;

  IF v_subtotal >= 1000 THEN
    NEW.delivery_charge := 0;
  ELSE
    NEW.delivery_charge := 10;
  END IF;

  NEW.total_amount := v_subtotal + NEW.delivery_charge;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_online_order_delivery_rules ON public.online_orders;
CREATE TRIGGER trg_online_order_delivery_rules
BEFORE INSERT ON public.online_orders
FOR EACH ROW
EXECUTE FUNCTION public.apply_online_order_delivery_rules();
