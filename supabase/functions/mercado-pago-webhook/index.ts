import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function verifySignature(secret: string, signature: string, requestId: string, dataId: string): Promise<boolean> {
  const parts = Object.fromEntries(signature.split(",").map((part) => {
    const [key, ...value] = part.trim().split("=");
    return [key, value.join("=")];
  }));
  if (!parts.ts || !parts.v1) return false;
  const manifest = `id:${dataId};request-id:${requestId};ts:${parts.ts};`;
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(manifest));
  const hex = Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
  return safeEqual(hex, parts.v1);
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405 });
  try {
    const secret = Deno.env.get("MERCADO_PAGO_WEBHOOK_SECRET");
    const accessToken = (Deno.env.get("MERCADO_PAGO_ACCESS_TOKEN") ?? "").replace(/^Bearer\\s+/i, "").trim();
    if (!secret || !accessToken) return Response.json({ error: "Webhook no configurado." }, { status: 503 });
    const url = new URL(req.url);
    let body: Record<string, unknown> = {};
    try { body = await req.json(); } catch (_) {}
    const data = body.data && typeof body.data === "object" ? body.data as Record<string, unknown> : {};
    const dataId = url.searchParams.get("data.id") ?? url.searchParams.get("id") ?? String(data.id ?? "");
    const signature = req.headers.get("x-signature") ?? "";
    const requestId = req.headers.get("x-request-id") ?? "";
    if (!dataId || !signature || !requestId || !(await verifySignature(secret, signature, requestId, dataId))) {
      return Response.json({ error: "Firma de Mercado Pago inválida." }, { status: 401 });
    }
    if (body.type && body.type !== "payment") return Response.json({ received: true });
    const response = await fetch(`https://api.mercadopago.com/v1/payments/${encodeURIComponent(dataId)}`, {
      headers: { Authorization: `Bearer ${accessToken}` }
    });
    const payment = await response.json();
    if (!response.ok) return Response.json({ error: "No se pudo verificar el pago en Mercado Pago." }, { status: 502 });
    if (payment.status !== "approved") return Response.json({ received: true, status: payment.status });
    const subscriptionId = String(payment.external_reference ?? "");
    const amount = Math.round(Number(payment.transaction_amount));
    if (!subscriptionId || !Number.isFinite(amount) || amount <= 0 || payment.currency_id !== "ARS") {
      return Response.json({ error: "Datos de pago incompletos o moneda incorrecta." }, { status: 400 });
    }
    const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
      (secretKeys ? JSON.parse(secretKeys).default : "");
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey);
    const { data: paymentRow, error } = await admin.rpc("process_commercial_payment_webhook", {
      p_subscription_id: subscriptionId,
      p_amount_ars: amount,
      p_provider_payment_id: String(payment.id),
      p_metadata: { payment_status: payment.status, currency_id: payment.currency_id, payer_id: payment.payer?.id ?? null }
    });
    if (error) return Response.json({ error: error.message }, { status: 500 });
    const { data: paidSubscription, error: paidSubscriptionError } = await admin
      .from("commercial_subscriptions")
      .select("advertising_request_id")
      .eq("id", subscriptionId)
      .maybeSingle();
    if (paidSubscriptionError) return Response.json({ error: paidSubscriptionError.message }, { status: 500 });
    if (!paidSubscription?.advertising_request_id) {
      return Response.json({ received: true, payment_record_id: paymentRow });
    }
    const publishResponse = await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/publish-advertiser-campaign`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-internal-service-key": serviceKey,
      },
      body: JSON.stringify({ subscription_id: subscriptionId }),
    });
    if (!publishResponse.ok) {
      const publishError = await publishResponse.json().catch(() => ({}));
      return Response.json({
        received: true,
        payment_record_id: paymentRow,
        publication_pending: true,
        publication_error: publishError.error ?? "No se pudo publicar automáticamente la campaña.",
      }, { status: 502 });
    }
    const publication = await publishResponse.json();
    return Response.json({ received: true, payment_record_id: paymentRow, publication });
  } catch (error) {
    return Response.json({ error: error instanceof Error ? error.message : "Error interno." }, { status: 500 });
  }
});