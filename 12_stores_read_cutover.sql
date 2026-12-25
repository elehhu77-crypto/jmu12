-- يطبق هذا الملف بعد نشر إصدار التطبيق الذي يستخدم store_public و my_stores.
-- لا تطبقه قبل تحديث التطبيق؛ النسخ القديمة تقرأ stores مباشرة.
begin;

-- القراءة المباشرة من الجدول الأساسي تصبح للمالك/موظفي المتجر فقط.
drop policy if exists stores_read on public.stores;
create policy stores_read
on public.stores
for select
to authenticated
using (
  owner_id = (select auth.uid())
  or private.is_store_member(id)
);

-- إزالة صلاحية قراءة أعمدة الجدول الأساسي، ثم الإبقاء على مفاتيح لازمة
-- لفلترة PATCH وعلى مفتاح idempotency في upsert إنشاء المتجر.
revoke select on table public.stores from public, anon, authenticated;
do $$
declare c record;
begin
  for c in
    select column_name
    from information_schema.columns
    where table_schema = 'public' and table_name = 'stores'
  loop
    execute format(
      'revoke select (%I) on table public.stores from public, anon, authenticated',
      c.column_name
    );
  end loop;
end
$$;

grant select (id, client_request_id) on table public.stores to authenticated;

commit;
