-- Hashwin Super Market: admin-only deletion for online orders
-- Compatible with the existing staff_profiles admin model.
-- Allows Admin to remove any explicitly selected order (including Pending).
-- Run once in Supabase Dashboard > SQL Editor.

create or replace function public.admin_delete_online_order(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_deleted integer;
begin
  if auth.uid() is null or not exists (
    select 1
    from public.staff_profiles
    where user_id = auth.uid()
      and role = 'admin'
  ) then
    raise exception 'இந்தச் செயலை கடை Admin மட்டுமே செய்ய முடியும்'
      using errcode = '42501';
  end if;

  if p_order_id is null then
    raise exception 'சரியான Order ID வழங்கப்படவில்லை';
  end if;

  -- Delete only the exact order ID explicitly sent by the Admin UI.
  delete from public.online_orders
  where id = p_order_id;

  get diagnostics v_deleted = row_count;

  if v_deleted = 0 then
    raise exception 'இந்த ஆர்டர் கிடைக்கவில்லை அல்லது ஏற்கனவே நீக்கப்பட்டுள்ளது.';
  end if;

  -- Existing online_order_items foreign key cascades on parent deletion.
  return true;
end;
$$;

revoke all on function public.admin_delete_online_order(uuid) from public, anon;
grant execute on function public.admin_delete_online_order(uuid) to authenticated;
