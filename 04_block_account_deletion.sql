-- منع حذف الحساب إذا كان عليه ديون غير مسددة أو لديه رصيد في المحفظة.
-- الرفض يتم في الخادم (لا يمكن تجاوزه من التطبيق). رموز الخطأ: JK_BLOCK_WALLET / JK_BLOCK_DEBT
create or replace function private.delete_my_account()
returns timestamp with time zone
language plpgsql security definer set search_path to '' as $$
declare t timestamptz := now(); v_bal numeric := 0; v_debt numeric := 0; v_pk text;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;

  select coalesce(w.balance,0) into v_bal from public.wallets w where w.user_id = auth.uid();
  if coalesce(v_bal,0) <> 0 then
    raise exception 'JK_BLOCK_WALLET' using errcode = 'P0001';
  end if;

  select public.phone_key(p.phone) into v_pk from public.profiles p where p.id = auth.uid();
  if coalesce(v_pk,'') <> '' then
    select coalesce(sum(greatest(n.net,0)),0) into v_debt from (
      select u.store_id, sum(u.amt) as net from (
        select d.store_id, d.amount as amt from public.debts d where d.phone_key = v_pk
        union all
        select dp.store_id, -dp.amount from public.debt_payments dp where dp.phone_key = v_pk
      ) u group by u.store_id) n;
    if v_debt > 0 then
      raise exception 'JK_BLOCK_DEBT' using errcode = 'P0001';
    end if;
  end if;

  update public.profiles set deletion_requested_at = t where id = auth.uid();
  return t;
end $$;
