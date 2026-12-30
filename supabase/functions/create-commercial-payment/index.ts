import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const publishableKeys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
    const anonKey = publishableKeys
      ? JSON.parse(publishableKeys).default
      : (Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!);
    const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
      (secretKeys ? JSON.parse(secretKeys).default : "");
    const accessToken = (Deno.env.get("MERCADO_PAGO_ACCESS_TOKEN") ?? "").replace(/^Bearer\\s+/i, "").trim();
    if (!accessToken) return Response.json({ error: "Falta configurar MERCADO_PAGO_ACCESS_TOKEN en Supabase." }, { status: 503, headers: cors });
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return Response.json({ error: "Iniciá sesión para continuar." }, { status: 401, headers: cors });
    const userClient = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user) return Response.json({ error: "Sesión inválida." }, { status: 401, headers: cors });
    const { subscription_id } = await req.json();
    if (typeof subscription_id !== "string") return Response.json({ error: "Falta subscription_id." }, { status: 400, headers: cors });
    const admin = createClient(supabaseUrl, serviceKey);
    const { data: sub, error: subError } = await admin.from("commercial_subscriptions")
      .select("id,business_id,advertising_request_id,plan_code,pending_plan_code,amount_ars,initial_payment_ars,pending_amount_ars,honorary_medal,status")
      .eq("id", subscription_id).maybeSingle();
    if (subError || !sub) return Response.json({ error: "No se encontró el plan." }, { status: 404, headers: cors });
    const { data: isAdmin } = await userClient.rpc("is_admin");
    let payerEmail = userData.user.email ?? undefined;
    if (sub.business_id) {
      const { data: business } = await admin.from("businesses").select("owner_id,email").eq("id", sub.business_id).maybeSingle();
      if (!business || (business.owner_id !== userData.user.id && isAdmin !== true)) return Response.json({ error: "No tenés permiso para pagar este plan." }, { status: 403, headers: cors });
      payerEmail = business.email || payerEmail;
    } else if (sub.advertising_request_id) {
      if (isAdmin !== true) return Response.json({ error: "Solo administración puede generar el cobro de este auspiciante." }, { status: 403, headers: cors });
      const { data: request } = await admin.from("advertising_requests").select("contact_email").eq("id", sub.advertising_request_id).maybeSingle();
      payerEmail = request?.contact_email || payerEmail;
    } else return Response.json({ error: "El plan no tiene titular asociado." }, { status: 400, headers: cors });
    if (sub.honorary_medal) return Response.json({ error: "Este auspiciante tiene una Medalla Honorífica y no necesita pagar." }, { status: 409, headers: cors });
    if (sub.status === "cancelled") return Response.json({ error: "Este plan está cancelado." }, { status: 409, headers: cors });
    const amount = Number(sub.pending_amount_ars ?? sub.initial_payment_ars ?? sub.amount_ars);
    if (!Number.isFinite(amount) || amount <= 0) return Response.json({ error: "El plan seleccionado no requiere pago." }, { status: 400, headers: cors });
    const preference = {
      items: [{ title: `PET CONECTA - ${sub.pending_plan_code ?? sub.plan_code}`, quantity: 1, currency_id: "ARS", unit_price: amount }],
      external_reference: sub.id,
      notification_url: `${supabaseUrl}/functions/v1/mercado-pago-webhook`,
      back_urls: {
        success: "https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html?payment=success",
        pending: "https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html?payment=pending",
        failure: "https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html?payment=failure"
      },
      auto_return: "approved",
      payer: payerEmail ? { email: payerEmail } : undefined,
      metadata: { subscription_id: sub.id, plan_code: sub.pending_plan_code ?? sub.plan_code }
    };
    const mpResponse = await fetch("https://api.mercadopago.com/checkout/preferences", {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json", "X-Idempotency-Key": crypto.randomUUID() },
      body: JSON.stringify(preference)
    });
    const mpData = await mpResponse.json();
    if (!mpResponse.ok) return Response.json({ error: mpData?.message ?? "Mercado Pago no pudo crear el enlace de pago." }, { status: 502, headers: cors });
    return Response.json({ init_point: mpData.init_point, preference_id: mpData.id }, { headers: cors });
  } catch (error) {
    return Response.json({ error: error instanceof Error ? error.message : "Error interno." }, { status: 500, headers: cors });
  }
});