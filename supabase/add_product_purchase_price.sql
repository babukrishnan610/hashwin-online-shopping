-- Hashwin Super Market: add purchase price to products
-- Admin-only field; customer app continues to use selling_price.
alter table public.products
add column if not exists purchase_price numeric(12,2) not null default 0;

comment on column public.products.purchase_price is
'Admin-only purchase cost per product unit; not displayed in customer shopping app.';
