// Supabase Edge Function: send-push (OneSignal)
// Secrets: ONESIGNAL_APP_ID, ONESIGNAL_REST_API_KEY, PUSH_WEBHOOK_SECRET
// الطلب: POST { event: "order_created"|"order_status_changed"|"wallet_changed", event_id: "123", user_ids: ["uuid",...] }
// user_ids = معرّفات مستخدمي Supabase = external_id في OneSignal (يُضبط من التطبيق عبر OneSignal.login)
const APP_ID = Deno.env.get("ONESIGNAL_APP_ID") ?? "";
const API_KEY = Deno.env.get("ONESIGNAL_REST_API_KEY") ?? "";
const SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";

const TEXT: Record<string, [string, string]> = {
  order_created: ["طلب جديد", "لديك طلب جديد"],
  order_status_changed: ["تحديث الطلب", "تغيّرت حالة أحد طلباتك"],
  wallet_changed: ["المحفظة", "هناك تحديث على محفظتك"],
  approval_request: ["بانتظار موافقتك", "لديك فاتورة أو دين جديد، افتح التطبيق للقبول أو الرفض"],
  approval_accepted: ["تم القبول", "قبِل الزبون طلبك"],
  approval_rejected: ["تم الرفض", "رفض الزبون طلبك"],
};

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  if (!SECRET || req.headers.get("x-webhook-secret") !== SECRET) return new Response("forbidden", { status: 403 });
  if (!APP_ID || !API_KEY) return Response.json({ error: "onesignal_not_configured" }, { status: 500 });

  let body: any;
  try { body = await req.json(); } catch { return new Response("bad json", { status: 400 }); }
  const { event, event_id, user_ids } = body ?? {};
  const text = TEXT[event];
  const ids: string[] = Array.isArray(user_ids)
    ? [...new Set(user_ids.filter((x: unknown) => typeof x === "string" && x))] : [];
  if (!text || !ids.length) return new Response("bad request", { status: 400 });

  let sent = 0;
  const errors: unknown[] = [];
  for (let i = 0; i < ids.length; i += 1000) {
    const r = await fetch("https://api.onesignal.com/notifications", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Key ${API_KEY}` },
      body: JSON.stringify({
        app_id: APP_ID,
        target_channel: "push",
        include_aliases: { external_id: ids.slice(i, i + 1000) },
        headings: { en: text[0], ar: text[0] },     // نص عام بلا بيانات مالية/شخصية
        contents: { en: text[1], ar: text[1] },
        data: { event, event_id: String(event_id ?? "") },   // معرّف الحدث فقط
        priority: 10,
      }),
    });
    const j = await r.json().catch(() => ({}));
    if (r.ok) { sent += Number(j.recipients ?? 0); if (j.errors) errors.push(j.errors); }
    else errors.push({ status: r.status, errors: j.errors });
  }
  return Response.json({ sent, errors });
});
