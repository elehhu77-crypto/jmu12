-- مشتريات المتجر: الطلب باسم متجر، ثم استلامه في المخزون بعد التسليم
begin;

alter table public.orders
  add column if not exists buyer_store_id bigint references public.stores(id) on delete set null,
  add column if not exists received_at timestamptz;
create index if not exists orders_buyer_store_idx
  on public.orders (buyer_store_id, id desc) where buyer_store_id is not null;

-- يمنع تعديل الخانتين مباشرة من التطبيق (فقط عبر الدوال بالأسفل)
create or replace function public.trg_guard_purchase_cols()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user in ('anon','authenticated')
     and (new.buyer_store_id is distinct from old.buyer_store_id
          or new.received_at is distinct from old.received_at) then
    raise exception 'not allowed';
  end if;
  return new;
end $$;
drop trigger if exists guard_purchase_cols on public.orders;
create trigger guard_purchase_cols before update on public.orders
  for each row execute function public.trg_guard_purchase_cols();

-- 1) بعد إرسال الطلب: تسجيله باسم متجري
create or replace function public.set_order_buyer_store(p_order_id bigint, p_store_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not coalesce(private.has_store_permission(p_store_id,'p'), false) then
    raise exception 'not allowed';
  end if;
  update public.orders set buyer_store_id = p_store_id
   where id = p_order_id and customer_id = (select auth.uid())
     and store_id <> p_store_id
     and (buyer_store_id is null or buyer_store_id = p_store_id);
  if not found then raise exception 'order not found'; end if;
end $$;

-- 2) قائمة مشتريات المتجر
create or replace function public.store_purchases(p_store_id bigint, p_before bigint default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not coalesce(private.has_store_permission(p_store_id,'p'), false) then
    raise exception 'not allowed';
  end if;
  return coalesce((
    select jsonb_agg(x.j order by x.id desc) from (
      select o.id, jsonb_build_object(
        'id',o.id,'date',o.created_at,'supplier',s.name,'total',o.total,
        'delivery_fee',o.delivery_fee,'status',o.status,'rejected',o.rejected,
        'received_at',o.received_at,
        'items',(select jsonb_agg(jsonb_build_object(
            'item_id',i.id,'name',i.product_name,'unit',i.unit,'qty',i.qty,
            'buy_price',i.unit_price,'barcode',sp.barcode,'image_url',sp.image_url,
            'my_product_id',m.id,'my_sale_mode',m.sale_mode,'my_price',m.price) order by i.id)
          from public.order_items i
          left join public.products sp on sp.id = i.product_id
          left join lateral (
            select p.id, p.sale_mode, p.price from public.products p
             where p.store_id = p_store_id
               and case when nullif(sp.barcode,'') is not null then p.barcode = sp.barcode
                        else p.name = i.product_name end
             order by p.is_active desc, p.id limit 1) m on true
          where i.order_id = o.id)) as j
      from public.orders o join public.stores s on s.id = o.store_id
      where o.buyer_store_id = p_store_id and (p_before is null or o.id < p_before)
      order by o.id desc limit 20) x), '[]'::jsonb);
end $$;

-- 3) الاستلام: p_prices = {"item_id": سعر البيع}
create or replace function public.receive_purchase(p_order_id bigint, p_prices jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  o public.orders;
  r record;
  m public.products;
  v_sell numeric;
  v_qty int;
  v_buy numeric;
  v_pcs int;
begin
  select * into o from public.orders where id = p_order_id for update;
  if not found or o.buyer_store_id is null
     or not coalesce(private.has_store_permission(o.buyer_store_id,'p'), false) then
    raise exception 'not allowed';
  end if;
  if o.received_at is not null then raise exception 'تم استلام هذه الفاتورة من قبل'; end if;
  if o.rejected or o.status < 3 then raise exception 'الطلب لم يتم تسليمه بعد'; end if;

  for r in
    select i.id, i.product_name, i.unit, i.qty, i.unit_price,
           sp.barcode, sp.image_url, sp.pcs_per_carton, sp.category, sp.icon
      from public.order_items i
      left join public.products sp on sp.id = i.product_id
     where i.order_id = o.id order by i.id
  loop
    v_sell := (p_prices->>(r.id::text))::numeric;
    if v_sell is null or v_sell <= 0 then
      raise exception 'أدخل سعر البيع: %', r.product_name;
    end if;
    v_qty := r.qty;
    v_buy := r.unit_price;

    select * into m from public.products p
     where p.store_id = o.buyer_store_id
       and case when nullif(r.barcode,'') is not null then p.barcode = r.barcode
                else p.name = r.product_name end
     order by p.is_active desc, p.id limit 1
     for update;

    if found then
      v_pcs := coalesce(nullif(m.pcs_per_carton,0), nullif(r.pcs_per_carton,0));
      if m.sale_mode = 'p' and r.unit = 'carton' then
        if v_pcs is null then raise exception 'عدد القطع في الكرتونة غير معروف: %', r.product_name; end if;
        v_qty := r.qty * v_pcs;
        v_buy := round(r.unit_price / v_pcs, 3);
      elsif m.sale_mode <> 'p' and r.unit = 'piece' then
        if v_pcs is null or r.qty % v_pcs <> 0 then
          raise exception 'القطع لا تكمل كراتين: %', r.product_name;
        end if;
        v_qty := r.qty / v_pcs;
        v_buy := r.unit_price * v_pcs;
      end if;
      update public.products
         set price = v_sell,
             piece_price = case when sale_mode = 'p' and piece_price is not null
                                then v_sell else piece_price end
       where id = m.id;
    else
      insert into public.products(
        store_id, name, category, price, sale_mode, pcs_per_carton,
        piece_price, icon, image_url, barcode)
      values (
        o.buyer_store_id, r.product_name, coalesce(r.category,'f'), v_sell,
        case when r.unit = 'piece' then 'p' else 'c' end, r.pcs_per_carton,
        case when r.unit = 'piece' then v_sell end,
        coalesce(r.icon,'box'), r.image_url, r.barcode)
      returning * into m;
    end if;

    insert into public.product_private as pp(product_id, store_id, buy_price, stock)
    values (m.id, o.buyer_store_id, v_buy, v_qty)
    on conflict (product_id) do update
      set buy_price = excluded.buy_price,
          stock = coalesce(pp.stock,0) + excluded.stock,
          updated_at = now();
  end loop;

  update public.orders set received_at = now() where id = o.id;
end $$;

revoke all on function public.set_order_buyer_store(bigint,bigint) from public, anon;
revoke all on function public.store_purchases(bigint,bigint) from public, anon;
revoke all on function public.receive_purchase(bigint,jsonb) from public, anon;
grant execute on function public.set_order_buyer_store(bigint,bigint) to authenticated;
grant execute on function public.store_purchases(bigint,bigint) to authenticated;
grant execute on function public.receive_purchase(bigint,jsonb) to authenticated;

commit;

-- تعديل: السماح بتغيير «الطلب لـ» (أو إرجاعه شخصياً) ما دامت البضاعة لم تُستلم
create or replace function public.set_order_buyer_store(p_order_id bigint, p_store_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_store_id is not null and not coalesce(private.has_store_permission(p_store_id,'p'), false) then
    raise exception 'not allowed';
  end if;
  update public.orders set buyer_store_id = p_store_id
   where id = p_order_id and customer_id = (select auth.uid())
     and (p_store_id is null or store_id <> p_store_id)
     and received_at is null;
  if not found then raise exception 'order not found'; end if;
end $$;
