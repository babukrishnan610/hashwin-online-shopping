-- Product image support for Hashwin Super Market
alter table public.products add column if not exists image_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images', 'product-images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "Public can view product images" on storage.objects;
create policy "Public can view product images" on storage.objects
for select to anon, authenticated using (bucket_id = 'product-images');

drop policy if exists "Authenticated admins upload product images" on storage.objects;
create policy "Authenticated admins upload product images" on storage.objects
for insert to authenticated with check (bucket_id = 'product-images');

drop policy if exists "Authenticated admins update product images" on storage.objects;
create policy "Authenticated admins update product images" on storage.objects
for update to authenticated using (bucket_id = 'product-images') with check (bucket_id = 'product-images');

drop policy if exists "Authenticated admins delete product images" on storage.objects;
create policy "Authenticated admins delete product images" on storage.objects
for delete to authenticated using (bucket_id = 'product-images');
