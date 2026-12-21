-- طلبات موافقة الزبون: الفاتورة/الدين لا يُسجَّل إلا بعد قبول الزبون
create table public.approval_requests(
  id bigint generated always as identity primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('invoice','debt')),
  payload jsonb not null,
  total numeric not null check (total > 0),
  status text not null default 'pending' check (status in ('pending','accepted','rejected')),
  created_by uuid not null,
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  client_request_id text not null unique
);
create index approval_requests_user_idx on public.approval_requests(user_id) where status='pending';
create index approval_requests_store_idx on public.approval_requests(store_id);
alter table public.approval_requests enable row level security;
revoke all on public.approval_requests from anon, authenticated;
grant select on public.approval_requests to authenticated;
create policy approval_select on public.approval_requests for select to authenticated
  using (user_id = (select auth.uid())
    or private.has_store_permission(store_id, case when kind='debt' then 'd' else 'i' end));

create function private.create_approval(p_store_id bigint, p_kind text, p_phone text, p_payload jsonb, p_request_id text)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare v_user uuid; v_total numeric; v_id bigint; v_store text; v_payload jsonb := p_payload;
begin
  if p_kind is null or p_kind not in ('invoice','debt')
     or not coalesce(private.has_store_permission(p_store_id, case when p_kind='debt' then 'd' else 'i' end), false) then
    raise exception 'not allowed';
  end if;
  if coalesce(p_request_id,'')='' or length(public.phone_key(p_phone)) < 9 then raise exception 'invalid request'; end if;
  select id into v_user from public.profiles
   where public.phone_key(phone)=public.phone_key(p_phone) and not coalesce(is_disabled,false) limit 1;
  if v_user is null then return jsonb_build_object('no_user', true); end if;
  if p_kind='invoice' then
    if exists (select 1 from jsonb_array_elements(v_payload->'items') e
               where coalesce((e->>'q')::numeric,0) <= 0 or coalesce((e->>'p')::numeric,-1) < 0) then
      raise exception 'invalid items';
    end if;
    select coalesce(sum((e->>'p')::numeric * (e->>'q')::numeric),0)/1000 into v_total
      from jsonb_array_elements(v_payload->'items') e;
  else
    v_total := (v_payload->>'amount')::numeric;
  end if;
  if v_total is null or v_total <= 0 then raise exception 'invalid total'; end if;
  insert into public.approval_requests(store_id,user_id,kind,payload,total,created_by,client_request_id)
  values (p_store_id, v_user, p_kind, v_payload || jsonb_build_object('phone',p_phone), v_total, auth.uid(), p_request_id)
  on conflict (client_request_id) do nothing returning id into v_id;
  if v_id is null then return jsonb_build_object('duplicate', true); end if;
  select name into v_store from public.stores where id=p_store_id;
  insert into public.notifications(user_id,store_id,kind,message,meta)
  values (v_user, p_store_id, 'general',
    format('%s: %s بقيمة %s د.ل بانتظار موافقتك', v_store, case when p_kind='debt' then 'دين' else 'فاتورة' end, v_total),
    jsonb_build_object('approval', v_id));
  return jsonb_build_object('id', v_id);
end $$;

create function private.respond_approval(p_id bigint, p_accept boolean)
returns text language plpgsql security definer set search_path to '' as $$
declare r public.approval_requests; d jsonb; v_status text;
begin
  select * into r from public.approval_requests where id=p_id and user_id=auth.uid() for update;
  if not found then raise exception 'not found'; end if;
  if r.status <> 'pending' then return r.status; end if;
  if p_accept is null then raise exception 'invalid answer'; end if;
  d := r.payload;
  v_status := case when p_accept then 'accepted' else 'rejected' end;
  if p_accept then
    if r.kind='invoice' then
      insert into public.store_invoices(store_id,customer_name,customer_phone,payment_method,total,created_by,items,cartons,client_request_id)
      values (r.store_id, d->>'name', d->>'phone',
        case when d->>'pay' in ('credit','bank') then d->>'pay' else 'cash' end,
        r.total, r.created_by, d->'items', coalesce((d->>'cartons')::int,0), r.client_request_id);
    else
      insert into public.debts(store_id,customer_id,customer_name,customer_phone,amount,reason,due_at,client_request_id)
      values (r.store_id,
        (select id from public.store_customers c where c.store_id=r.store_id and public.phone_key(c.phone)=public.phone_key(d->>'phone') limit 1),
        coalesce(nullif(d->>'name',''), d->>'phone'), d->>'phone', r.total, d->>'reason', (d->>'due')::timestamptz, r.client_request_id);
    end if;
  end if;
  update public.approval_requests set status=v_status, decided_at=now() where id=r.id;
  insert into public.notifications(user_id,store_id,kind,message,meta)
  values (r.created_by, r.store_id, 'general',
    format('%s الزبون %s %s بقيمة %s د.ل', case when p_accept then 'قبِل' else 'رفض' end,
      coalesce(d->>'name', d->>'phone'), case when r.kind='debt' then 'الدين' else 'الفاتورة' end, r.total),
    jsonb_build_object('approval', r.id));
  return v_status;
end $$;

create function public.create_approval(p_store_id bigint, p_kind text, p_phone text, p_payload jsonb, p_request_id text)
returns jsonb language sql set search_path to '' as $$ select private.create_approval(p_store_id,p_kind,p_phone,p_payload,p_request_id) $$;
create function public.respond_approval(p_id bigint, p_accept boolean)
returns text language sql set search_path to '' as $$ select private.respond_approval(p_id,p_accept) $$;

revoke all on function private.create_approval(bigint,text,text,jsonb,text), private.respond_approval(bigint,boolean),
  public.create_approval(bigint,text,text,jsonb,text), public.respond_approval(bigint,boolean) from public, anon;
grant execute on function private.create_approval(bigint,text,text,jsonb,text), private.respond_approval(bigint,boolean),
  public.create_approval(bigint,text,text,jsonb,text), public.respond_approval(bigint,boolean) to authenticated;

-- مطبَّق على المشروع (migration: approval_requests_request_id_len)
alter table public.approval_requests add constraint approval_requests_client_request_id_len check (char_length(client_request_id) between 8 and 64);
