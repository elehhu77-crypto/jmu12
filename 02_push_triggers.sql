-- يربط أحداث الطلبات والمحفظة بدالة send-push (OneSignal). مطبّق مسبقاً على المشروع.
create extension if not exists pg_net;

create table if not exists public.push_config (
  id int primary key default 1 check (id = 1), url text not null, secret text not null);
alter table public.push_config enable row level security;
insert into public.push_config (url, secret)
values ('https://nphzmrfblrabqkczqgka.supabase.co/functions/v1/send-push', 'CHANGE_ME')
on conflict (id) do update set url = excluded.url;
-- بعد وضع PUSH_WEBHOOK_SECRET:  update public.push_config set secret = 'نفس-السر' where id = 1;

create or replace function public.push_notify(p_event text, p_event_id text, p_users uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare c public.push_config%rowtype;
begin
  if p_users is null or cardinality(p_users) = 0 then return; end if;
  select * into c from public.push_config where id = 1;
  if c.url is null or c.secret = 'CHANGE_ME' then return; end if;
  perform net.http_post(url := c.url,
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret',c.secret),
    body := jsonb_build_object('event',p_event,'event_id',p_event_id,'user_ids',to_jsonb(p_users)));
exception when others then null;
end $$;
revoke all on function public.push_notify(text,text,uuid[]) from public, anon, authenticated;

create or replace function public.trg_push_order_created()
returns trigger language plpgsql security definer set search_path = public as $$
declare u uuid[];
begin
  select array_agg(distinct x) into u from (
    select owner_id as x from public.stores where id = new.store_id
    union select user_id from public.store_staff where store_id = new.store_id and status = 'ok') t where x is not null;
  perform public.push_notify('order_created', new.id::text, u);
  return new;
end $$;
drop trigger if exists push_order_created on public.orders;
create trigger push_order_created after insert on public.orders for each row execute function public.trg_push_order_created();

create or replace function public.trg_push_order_status()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is not distinct from old.status and new.accepted is not distinct from old.accepted
     and new.rejected is not distinct from old.rejected then return new; end if;
  if new.customer_id is not null then
    perform public.push_notify('order_status_changed', new.id::text, array[new.customer_id]); end if;
  return new;
end $$;
drop trigger if exists push_order_status on public.orders;
create trigger push_order_status after update on public.orders for each row execute function public.trg_push_order_status();

create or replace function public.trg_push_wallet()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.balance is not distinct from old.balance then return new; end if;
  if new.user_id is not null then
    perform public.push_notify('wallet_changed', new.user_id::text, array[new.user_id]); end if;
  return new;
end $$;
drop trigger if exists push_wallet on public.wallets;
create trigger push_wallet after update on public.wallets for each row execute function public.trg_push_wallet();
