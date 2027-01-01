-- Run once in Supabase SQL Editor to add MRP support.
alter table public.products
  add column if not exists mrp numeric(12,2) not null default 0;
alter table public.products
  add constraint products_mrp_nonnegative check (mrp >= 0);
