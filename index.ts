import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

const ACTIONS: Record<string, { rpc: string; fields: string[] }> = {
  is_customer_blocked: { rpc: "edge_is_customer_blocked", fields: ["p_store_id", "p_phone"] },
  receive_purchase: { rpc: "edge_receive_purchase", fields: ["p_order_id", "p_prices"] },
  report_customer: { rpc: "edge_report_customer", fields: ["p_store_id", "p_phone", "p_name", "p_reason", "p_note"] },
  set_customer_block: { rpc: "edge_set_customer_block", fields: ["p_store_id", "p_phone", "p_blocked"] },
  set_order_buyer_store: { rpc: "edge_set_order_buyer_store", fields: ["p_order_id", "p_store_id"] },
  store_purchases: { rpc: "edge_store_purchases", fields: ["p_store_id", "p_before"] },
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: CORS });
}

function isPositiveId(value: unknown): value is number {
  return Number.isSafeInteger(value) && Number(value) > 0;
}

function validParams(action: string, p: Record<string, unknown>): boolean {
  switch (action) {
    case "is_customer_blocked":
      return isPositiveId(p.p_store_id) && typeof p.p_phone === "string" && p.p_phone.length >= 9 && p.p_phone.length <= 30;
    case "receive_purchase":
      return isPositiveId(p.p_order_id) && !!p.p_prices && typeof p.p_prices === "object" &&
        !Array.isArray(p.p_prices) && Object.keys(p.p_prices as object).length <= 500 &&
        Object.entries(p.p_prices as Record<string, unknown>).every(([k, v]) => /^\d+$/.test(k) && typeof v === "number" && Number.isFinite(v) && v > 0);
    case "report_customer":
      return isPositiveId(p.p_store_id) && typeof p.p_phone === "string" && p.p_phone.length >= 9 &&
        typeof p.p_name === "string" && typeof p.p_reason === "string" && typeof p.p_note === "string";
    case "set_customer_block":
      return isPositiveId(p.p_store_id) && typeof p.p_phone === "string" && p.p_phone.length >= 9 && typeof p.p_blocked === "boolean";
    case "set_order_buyer_store":
      return isPositiveId(p.p_order_id) && (p.p_store_id === null || isPositiveId(p.p_store_id));
    case "store_purchases":
      return isPositiveId(p.p_store_id) && (p.p_before == null || isPositiveId(p.p_before));
    default:
      return false;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (req.method !== "POST") return json({ message: "method not allowed" }, 405);
  if (!SUPABASE_URL || !ANON_KEY || !SERVICE_ROLE_KEY) {
    console.error("[secure-store-rpc] missing server configuration");
    return json({ message: "الخدمة غير مهيأة حالياً" }, 503);
  }

  const authorization = req.headers.get("authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(authorization);
  if (!match) return json({ message: "يرجى تسجيل الدخول من جديد" }, 401);
  const token = match[1].trim();

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return json({ message: "بيانات الطلب غير صحيحة" }, 400);
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) return json({ message: "بيانات الطلب غير صحيحة" }, 400);

  const payload = body as { action?: unknown; params?: unknown };
  const action = typeof payload.action === "string" ? payload.action : "";
  const spec = ACTIONS[action];
  if (!spec || !payload.params || typeof payload.params !== "object" || Array.isArray(payload.params)) {
    return json({ message: "العملية المطلوبة غير مدعومة" }, 400);
  }
  const params = payload.params as Record<string, unknown>;
  if (!validParams(action, params)) return json({ message: "بيانات العملية غير مكتملة أو غير صحيحة" }, 400);

  const authClient = createClient(SUPABASE_URL, ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !userData.user) return json({ message: "انتهت الجلسة، سجّل الدخول من جديد" }, 401);

  // actor ID is always taken from the verified Auth response, never from client input.
  const rpcArgs: Record<string, unknown> = { p_actor: userData.user.id };
  for (const field of spec.fields) rpcArgs[field] = params[field];

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc(spec.rpc, rpcArgs);
  if (error) {
    const message = error.message === "not allowed"
      ? "ليست لديك صلاحية لتنفيذ هذه العملية على هذا المتجر"
      : (/[\u0600-\u06FF]/.test(error.message) ? error.message : "تعذّر تنفيذ العملية، حاول مرة أخرى");
    const status = error.message === "not allowed" ? 403 : 400;
    return json({ message }, status);
  }

  return json({ ok: true, data });
});
