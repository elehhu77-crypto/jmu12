-- Stage 1: backend-only wrappers for the six store-sensitive RPC operations.
-- The old client-facing RPC grants are intentionally left in place during app rollout.
-- Revoke them only after the updated app has been published and adopted.

CREATE OR REPLACE FUNCTION public.edge_is_customer_blocked(p_actor uuid, p_store_id bigint, p_phone text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  RETURN public.is_customer_blocked(p_store_id,p_phone);
END $$;

CREATE OR REPLACE FUNCTION public.edge_receive_purchase(p_actor uuid, p_order_id bigint, p_prices jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  PERFORM public.receive_purchase(p_order_id,p_prices);
END $$;

CREATE OR REPLACE FUNCTION public.edge_report_customer(p_actor uuid, p_store_id bigint, p_phone text, p_name text, p_reason text, p_note text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  PERFORM public.report_customer(p_store_id,p_phone,p_name,p_reason,p_note);
END $$;

CREATE OR REPLACE FUNCTION public.edge_set_customer_block(p_actor uuid, p_store_id bigint, p_phone text, p_blocked boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  PERFORM public.set_customer_block(p_store_id,p_phone,p_blocked);
END $$;

CREATE OR REPLACE FUNCTION public.edge_set_order_buyer_store(p_actor uuid, p_order_id bigint, p_store_id bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  PERFORM public.set_order_buyer_store(p_order_id,p_store_id);
END $$;

CREATE OR REPLACE FUNCTION public.edge_store_purchases(p_actor uuid, p_store_id bigint, p_before bigint DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(),'') <> 'service_role' OR p_actor IS NULL THEN RAISE EXCEPTION 'not allowed'; END IF;
  PERFORM set_config('request.jwt.claim.sub', p_actor::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',p_actor,'role','authenticated')::text, true);
  RETURN public.store_purchases(p_store_id,p_before);
END $$;

REVOKE ALL ON FUNCTION public.edge_is_customer_blocked(uuid,bigint,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_receive_purchase(uuid,bigint,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_report_customer(uuid,bigint,text,text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_set_customer_block(uuid,bigint,text,boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_set_order_buyer_store(uuid,bigint,bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_store_purchases(uuid,bigint,bigint) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.edge_is_customer_blocked(uuid,bigint,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.edge_receive_purchase(uuid,bigint,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.edge_report_customer(uuid,bigint,text,text,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.edge_set_customer_block(uuid,bigint,text,boolean) TO service_role;
GRANT EXECUTE ON FUNCTION public.edge_set_order_buyer_store(uuid,bigint,bigint) TO service_role;
GRANT EXECUTE ON FUNCTION public.edge_store_purchases(uuid,bigint,bigint) TO service_role;
