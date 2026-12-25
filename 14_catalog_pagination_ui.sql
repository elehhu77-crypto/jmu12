-- Catalog paging endpoints used by the client UI.
-- All predicates run in PostgreSQL before LIMIT; each call returns at most 10 rows.

create or replace function public.catalog_stores_filtered_page(
  p_city text default null,
  p_section text default null,
  p_kind text default null,
  p_category text default null,
  p_after_id bigint default 0,
  p_limit integer default 10,
  p_query text default null
)
returns setof public.store_public
language sql
stable
set search_path to 'public', 'extensions'
as $function$
  select s.*
  from public.store_public s
  where s.id > coalesce(p_after_id, 0)
    and (p_city is null or p_city = '' or s.city = p_city)
    and (p_section is null or p_section = '' or s.section = p_section)
    and (p_kind is null or p_kind = '' or s.kind = p_kind)
    and (
      p_category is null or p_category = ''
      or exists (
        select 1 from public.products p
        where p.store_id = s.id and p.is_active is true and p.category = p_category
      )
      or exists (
        select 1
        from public.products p
        join public.store_categories c on c.id = p.store_category_id
        where p.store_id = s.id and p.is_active is true and c.name = p_category
      )
    )
    and (p_query is null or p_query = '' or s.name ilike '%' || p_query || '%')
  order by s.id
  limit least(greatest(coalesce(p_limit, 10), 1), 10)
$function$;

grant execute on function public.catalog_stores_filtered_page(text,text,text,text,bigint,integer,text) to anon, authenticated;

create or replace function public.catalog_products_filtered_page_v2(
  p_city text default null,
  p_section text default null,
  p_store_id bigint default null,
  p_category text default null,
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
    and (
      p_category is null or p_category = ''
      or p.category = p_category
      or exists (
        select 1 from public.store_categories c
        where c.id = p.store_category_id and c.name = p_category
      )
    )
    and (p_query is null or p_query = '' or p.name ilike '%' || p_query || '%')
  order by p.id
  limit least(greatest(coalesce(p_limit, 10), 1), 10)
$function$;

grant execute on function public.catalog_products_filtered_page_v2(text,text,bigint,text,bigint,integer,text) to anon, authenticated;

notify pgrst, 'reload schema';
