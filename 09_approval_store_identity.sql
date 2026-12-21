-- اسم المتجر وشعاره داخل طلب الموافقة (مطبَّق على المشروع)
create function public.trg_approval_store() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.payload := new.payload || (select jsonb_build_object('store_name', s.name, 'store_logo', s.logo_url) from public.stores s where s.id = new.store_id);
  return new;
end $$;
revoke all on function public.trg_approval_store() from public, anon, authenticated;
create trigger approval_store before insert on public.approval_requests
  for each row execute function public.trg_approval_store();
