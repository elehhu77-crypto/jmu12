-- إشعارات الهاتف لطلبات الموافقة (مطبَّق على المشروع). يحتاج send-push المحدَّث (index.ts)
create function public.trg_push_approval() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.push_notify('approval_request', new.id::text, array[new.user_id]);
  elsif old.status = 'pending' and new.status in ('accepted','rejected') then
    perform public.push_notify('approval_' || new.status, new.id::text, array[new.created_by]);
  end if;
  return new;
end $$;
revoke all on function public.trg_push_approval() from public, anon, authenticated;
create trigger push_approval after insert or update on public.approval_requests
  for each row execute function public.trg_push_approval();
