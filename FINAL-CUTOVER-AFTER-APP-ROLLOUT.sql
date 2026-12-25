-- RUN ONLY AFTER the updated app containing secure-store-rpc has been published
-- and old installed app versions are no longer expected to call the original RPCs.
-- This is intentionally NOT executed during stage 1 to avoid breaking old clients.

REVOKE ALL ON FUNCTION public.is_customer_blocked(bigint,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.receive_purchase(bigint,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.report_customer(bigint,text,text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_customer_block(bigint,text,boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_order_buyer_store(bigint,bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.store_purchases(bigint,bigint) FROM PUBLIC, anon, authenticated;

-- Internal wrappers remain callable only by service_role.
REVOKE ALL ON FUNCTION public.edge_is_customer_blocked(uuid,bigint,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_receive_purchase(uuid,bigint,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_report_customer(uuid,bigint,text,text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_set_customer_block(uuid,bigint,text,boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_set_order_buyer_store(uuid,bigint,bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edge_store_purchases(uuid,bigint,bigint) FROM PUBLIC, anon, authenticated;
