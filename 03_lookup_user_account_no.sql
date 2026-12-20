-- يجعل lookup_user ترجع معرّف الحساب (account_no) ليظهر في قائمة العملاء.
-- نفس شرط الصلاحية السابق (مالك المتجر فقط)، والتغيير إضافة حقل واحد.
create or replace function private.lookup_user(p_phone text, p_store_id bigint)
returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce((
    select jsonb_build_object('phone', p.phone, 'name', p.name, 'city', p.city, 'account_no', p.account_no)
    from public.profiles p
    where (select auth.uid()) is not null
      and p_store_id is not null
      and exists (select 1 from public.stores s where s.id = p_store_id and s.owner_id = (select auth.uid()))
      and public.phone_key(p.phone) = public.phone_key(p_phone)
      and public.phone_key(p_phone) <> ''
    limit 1), 'null'::jsonb);
$$;
