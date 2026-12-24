-- حظر عميل من متجر + بلاغ للمنصة
create table if not exists public.customer_blocks(
  store_id bigint not null references public.stores(id) on delete cascade,
  phone_key text not null, created_by uuid not null, created_at timestamptz not null default now(),
  primary key(store_id, phone_key));
create table if not exists public.customer_reports(
  id bigint generated always as identity primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  customer_name text, customer_phone text not null, reason text not null, note text,
  status text not null default 'new', created_by uuid not null, created_at timestamptz not null default now());
alter table public.customer_blocks enable row level security;
alter table public.customer_reports enable row level security;
revoke all on public.customer_blocks, public.customer_reports from anon, authenticated;

create or replace function public.is_customer_blocked(p_store_id bigint, p_phone text)
returns boolean language plpgsql security definer set search_path to '' as $$
begin
  if not coalesce(private.has_store_permission(p_store_id,'d'),false) then raise exception 'not allowed'; end if;
  return exists(select 1 from public.customer_blocks where store_id=p_store_id and phone_key=public.phone_key(p_phone));
end $$;

create or replace function public.set_customer_block(p_store_id bigint, p_phone text, p_blocked boolean)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not coalesce(private.has_store_permission(p_store_id,'d'),false) or length(public.phone_key(p_phone))<9 then raise exception 'not allowed'; end if;
  if p_blocked then
    insert into public.customer_blocks(store_id,phone_key,created_by) values(p_store_id,public.phone_key(p_phone),auth.uid()) on conflict do nothing;
  else
    delete from public.customer_blocks where store_id=p_store_id and phone_key=public.phone_key(p_phone);
  end if;
end $$;

create or replace function public.report_customer(p_store_id bigint, p_phone text, p_name text, p_reason text, p_note text)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not coalesce(private.has_store_permission(p_store_id,'d'),false) or length(public.phone_key(p_phone))<9 then raise exception 'not allowed'; end if;
  insert into public.customer_reports(store_id,customer_name,customer_phone,reason,note,created_by)
  values(p_store_id,left(p_name,120),left(p_phone,30),left(p_reason,80),left(p_note,500),auth.uid());
end $$;
revoke all on function public.is_customer_blocked(bigint,text), public.set_customer_block(bigint,text,boolean), public.report_customer(bigint,text,text,text,text) from public, anon;
grant execute on function public.is_customer_blocked(bigint,text), public.set_customer_block(bigint,text,boolean), public.report_customer(bigint,text,text,text,text) to authenticated;

-- المحظور لا يقدر يطلب من المتجر ولا يُرسل له دين/فاتورة
create or replace function public.trg_reject_blocked()
returns trigger language plpgsql security definer set search_path to '' as $$
declare u uuid := coalesce(to_jsonb(new)->>'customer_id', to_jsonb(new)->>'user_id')::uuid;
begin
  if exists(select 1 from public.customer_blocks b join public.profiles p on public.phone_key(p.phone)=b.phone_key
            where b.store_id=new.store_id and p.id=u) then raise exception 'customer blocked'; end if;
  return new;
end $$;
drop trigger if exists reject_blocked on public.orders;
create trigger reject_blocked before insert on public.orders for each row execute function public.trg_reject_blocked();
drop trigger if exists reject_blocked on public.approval_requests;
create trigger reject_blocked before insert on public.approval_requests for each row execute function public.trg_reject_blocked();
