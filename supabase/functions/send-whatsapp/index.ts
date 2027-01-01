import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  try {
    const token = Deno.env.get("WHATSAPP_ACCESS_TOKEN");
    const phoneNumberId = Deno.env.get("WHATSAPP_PHONE_NUMBER_ID");
    const shopNumber = Deno.env.get("WHATSAPP_SHOP_NUMBER") || "919551779607";
    const shopTemplate = Deno.env.get("WHATSAPP_NEW_ORDER_TEMPLATE") || "ikh_new_order";
    const statusTemplate = Deno.env.get("WHATSAPP_ORDER_STATUS_TEMPLATE") || "ikh_order_status";
    if (!token || !phoneNumberId) {
      return reply({ error: "WhatsApp Cloud API secrets are not configured in Supabase." }, 503);
    }

    const body = await req.json();
    const { kind, order } = body ?? {};
    if (!order?.id || !order?.customer_name || !order?.phone) {
      return reply({ error: "Missing order details." }, 400);
    }

    const customer = normalizePhone(order.phone);
    if (!customer) return reply({ error: "Invalid customer phone number." }, 400);

    const items = Array.isArray(order.items) ? order.items : [];
    const itemText = items.map((item: any) =>
      `${item.product_name} x ${item.quantity}`
    ).join(", ").slice(0, 900);
    const total = Number(order.total_amount || 0).toFixed(2);
    const status = String(order.status || "Pending");

    // Approved WhatsApp message templates are required for business-initiated messages.
    const templateName = kind === "new_order" ? shopTemplate : statusTemplate;
    const recipients = kind === "new_order"
      ? [{ to: shopNumber, components: [
          { type: "body", parameters: [
            { type: "text", text: String(order.customer_name).slice(0, 60) },
            { type: "text", text: String(order.phone).slice(0, 25) },
            { type: "text", text: String(order.delivery_address || "-").slice(0, 200) },
            { type: "text", text: itemText || "-" },
            { type: "text", text: total },
            { type: "text", text: status },
          ] }
        ] }]
      : [{ to: customer, components: [
          { type: "body", parameters: [
            { type: "text", text: String(order.customer_name).slice(0, 60) },
            { type: "text", text: String(order.id).slice(0, 80) },
            { type: "text", text: status },
            { type: "text", text: total },
          ] }
        ] }];

    const results = [];
    for (const recipient of recipients) {
      const response = await fetch(`https://graph.facebook.com/v21.0/${phoneNumberId}/messages`, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          recipient_type: "individual",
          to: recipient.to,
          type: "template",
          template: {
            name: templateName,
            language: { code: "en" },
            components: recipient.components,
          },
        }),
      });
      const data = await response.json();
      if (!response.ok) return reply({ error: "Meta WhatsApp API rejected the message.", details: data }, response.status);
      results.push(data);
    }
    return reply({ success: true, results });
  } catch (error) {
    return reply({ error: error instanceof Error ? error.message : "Unexpected error" }, 500);
  }
});

function normalizePhone(value: unknown): string {
  let digits = String(value || "").replace(/\\D/g, "");
  if (digits.startsWith("0")) digits = digits.slice(1);
  if (digits.length === 10) digits = "91" + digits;
  return digits.length >= 10 && digits.length <= 15 ? digits : "";
}
function reply(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
