-- جلب صفحة منتجات بالترقيم بالمفتاح (keyset) مع بحث اختياري بالاسم.
-- يستخدمه index.html في jkCatalogPage / jkCatalogSearch. مطبّق مسبقاً على المشروع.
-- الحدّ الأقصى 10 صفوف لكل استدعاء. RLS يُطبَّق على المستدعي (بدون security definer).
create or replace function public.catalog_products_page(
  p_store_id bigint default null,
  p_after_id bigint default 0,
  p_limit integer default 10,
  p_query text default null)
returns setof public.products
language sql stable
set search_path to 'public', 'extensions'
as $$
  select *
  from public.products p
  where p.id > coalesce(p_after_id, 0)
    and (p_store_id is null or p.store_id = p_store_id)
    and (p_query is null or p_query = '' or p.name ilike '%' || p_query || '%')
  order by p.id
  limit least(greatest(coalesce(p_limit, 10), 1), 10)
$$;

grant execute on function public.catalog_products_page(bigint, bigint, integer, text) to anon, authenticated;
