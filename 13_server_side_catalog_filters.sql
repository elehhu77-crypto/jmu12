-- Server-side city/section filters and bounded keyset pagination for catalog products.
create index if not exists stores_city_section_page_idx
  on public.stores (city, section, id)
  where is_active is true and is_suspended is false;

create index if not exists products_active_store_id_page_idx
  on public.products (store_id, id)
  where is_active is true;

create or replace function public.catalog_products_filtered_page(
  p_city text default null,
  p_section text default null,
  p_store_id bigint default null,
  p_after_id bigint default 0,
  p_limit integer default 10,
  p_query text default null
)
returns setof public.products
language sql
stable
set search_path to 'public', 'extensions'
as $function$
  select p.*
  from public.products p
  join public.stores s on s.id = p.store_id
  where p.id > coalesce(p_after_id, 0)
    and p.is_active is true
    and s.is_active is true
    and s.is_suspended is false
    and (p_city is null or p_city = '' or s.city = p_city)
    and (p_section is null or p_section = '' or s.section = p_section)
    and (p_store_id is null or p.store_id = p_store_id)
    and (p_query is null or p_query = '' or p.name ilike '%' || p_query || '%')
  order by p.id
  limit least(greatest(coalesce(p_limit, 10), 1), 10)
$function$;

grant execute on function public.catalog_products_filtered_page(text,text,bigint,bigint,integer,text) to anon, authenticated;
