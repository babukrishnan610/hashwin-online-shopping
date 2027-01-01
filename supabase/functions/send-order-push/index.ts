import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-ikh-webhook-secret" };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: cors });

  const expected = Deno.env.get("IKH_WEBHOOK_SECRET") ?? "";
  if (!expected || req.headers.get("x-ikh-webhook-secret") !== expected) {
    return new Response("Unauthorized", { status: 401, headers: cors });
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const publicKey = Deno.env.get("VAPID_PUBLIC_KEY") ?? "";
  const privateKey = Deno.env.get("VAPID_PRIVATE_KEY") ?? "";
  const subject = Deno.env.get("VAPID_SUBJECT") ?? "";
  if (!url || !serviceKey || !publicKey || !privateKey || !subject) {
    return new Response("Missing required Supabase/VAPID secrets", { status: 500, headers: cors });
  }
  const supabase = createClient(url, serviceKey);

  try {
    const payload = await req.json();
    const record = payload.record ?? payload;
    if (!record?.id) return new Response("Missing order record", { status: 400, headers: cors });

    const { count, error: countError } = await supabase
      .from("online_orders").select("id", { count: "exact", head: true }).ilike("status", "pending");
    if (countError) throw countError;

    const { data: subscriptions, error } = await supabase.from("push_subscriptions").select("subscription");
    if (error) throw error;

    webpush.setVapidDetails(subject, publicKey, privateKey);
    const message = JSON.stringify({
      title: "IKH Market · புதிய ஆர்டர்",
      body: "புதிய ஆர்டர் வந்துள்ளது. Pending ஆர்டர்கள்: " + (count ?? 1),
      count: count ?? 1,
      url: "/admin.html"
    });

    let sent = 0;
    const stale: string[] = [];
    for (const row of subscriptions ?? []) {
      try {
        await webpush.sendNotification(row.subscription, message);
        sent++;
      } catch (e) {
        if (e?.statusCode === 404 || e?.statusCode === 410) stale.push(row.subscription.endpoint);
      }
    }
    if (stale.length) await supabase.from("push_subscriptions").delete().in("endpoint", stale);
    return new Response(JSON.stringify({ ok: true, pending: count ?? 0, sent, removed: stale.length }), {
      headers: { ...cors, "Content-Type": "application/json" }
    });
  } catch (e) {
    console.error("IKH push error", e);
    return new Response(JSON.stringify({ error: String(e?.message ?? e) }), {
      status: 500, headers: { ...cors, "Content-Type": "application/json" }
    });
  }
});
