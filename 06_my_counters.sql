-- إجماليات المستخدم محسوبة على الخادم (لا تعتمد على كم سجل حمّله التطبيق):
--   orders = عدد فواتيره (RLS: نفس ما يراه في قائمته)
--   debt   = المستحق عليه بالدينار: ديون - دفعات (+ فواتير الآجل) لكل متجر، ويُحتسب الموجب فقط
create or replace function public.my_counters()
returns jsonb
language sql stable
set search_path to 'public'
as $$
  with me as (
    select public.phone_key(p.phone) as pk from public.profiles p where p.id = (select auth.uid())),
  u as (
    select d.store_id, d.amount::numeric as amt from public.debts d, me where me.pk <> '' and d.phone_key = me.pk
    union all
    select dp.store_id, -dp.amount::numeric from public.debt_payments dp, me where me.pk <> '' and dp.phone_key = me.pk
    union all
    select i.store_id, i.total::numeric from public.store_invoices i, me
     where me.pk <> '' and i.payment_method = 'credit' and public.phone_key(i.customer_phone) = me.pk),
  n as (select store_id, sum(amt) as net from u group by store_id)
  select jsonb_build_object(
    'orders', (select count(*) from public.orders),
    'debt',   coalesce((select sum(greatest(net, 0)) from n), 0));
$$;
grant execute on function public.my_counters() to authenticated;
