import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-internal-service-key",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
      (secretKeys ? JSON.parse(secretKeys).default : "");
    const publishableKeys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
    const publishableKey = publishableKeys
      ? JSON.parse(publishableKeys).default
      : (Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? Deno.env.get("SUPABASE_ANON_KEY") ?? "");
    if (!supabaseUrl || !serviceKey || !publishableKey) {
      return Response.json({ error: "Configuración de Supabase incompleta." }, { status: 503, headers: cors });
    }

    const internalKey = req.headers.get("x-internal-service-key") ?? "";
    const isInternal = safeEqual(internalKey, serviceKey);
    if (!isInternal) {
      const authHeader = req.headers.get("Authorization") ?? "";
      if (!authHeader.startsWith("Bearer ")) {
        return Response.json({ error: "Iniciá sesión como administrador." }, { status: 401, headers: cors });
      }
      const userClient = createClient(supabaseUrl, publishableKey, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data: userData, error: userError } = await userClient.auth.getUser();
      if (userError || !userData.user) {
        return Response.json({ error: "Sesión inválida." }, { status: 401, headers: cors });
      }
      const { data: isAdmin, error: adminError } = await userClient.rpc("is_admin");
      if (adminError || isAdmin !== true) {
        return Response.json({ error: "Solo administración puede publicar campañas." }, { status: 403, headers: cors });
      }
    }

    const body = await req.json();
    const subscriptionId = body?.subscription_id;
    if (typeof subscriptionId !== "string") {
      return Response.json({ error: "Falta subscription_id." }, { status: 400, headers: cors });
    }

    const admin = createClient(supabaseUrl, serviceKey);
    const { data: subscription, error: subscriptionError } = await admin
      .from("commercial_subscriptions")
      .select("id,advertising_request_id,plan_code,amount_ars,status,due_on,last_paid_at,honorary_medal,created_by")
      .eq("id", subscriptionId)
      .maybeSingle();
    if (subscriptionError || !subscription) {
      return Response.json({ error: "No se encontró la suscripción del auspiciante." }, { status: 404, headers: cors });
    }
    if (!subscription.advertising_request_id) {
      return Response.json({ error: "La suscripción no corresponde a un auspiciante." }, { status: 400, headers: cors });
    }
    const honorary = subscription.honorary_medal === true || subscription.status === "honorary";
    if (!honorary && (subscription.status !== "active" || !subscription.last_paid_at)) {
      return Response.json({ error: "La campaña espera la confirmación del pago." }, { status: 409, headers: cors });
    }
    if (honorary && !["active", "honorary"].includes(subscription.status)) {
      return Response.json({ error: "La Medalla Honorífica no está activa." }, { status: 409, headers: cors });
    }

    const { data: request, error: requestError } = await admin
      .from("advertising_requests")
      .select("id,advertiser_name,contact_email,phone,package_type,flyer_path,locality,province,notes,status,honorary_medal,ad_title,ad_description,website_url,whatsapp")
      .eq("id", subscription.advertising_request_id)
      .maybeSingle();
    if (requestError || !request) {
      return Response.json({ error: "No se encontró la solicitud del auspiciante." }, { status: 404, headers: cors });
    }
    if (!["approved", "published", "suspended"].includes(request.status)) {
      return Response.json({ error: "El material todavía no fue aprobado por administración." }, { status: 409, headers: cors });
    }

    const { data: existing, error: existingError } = await admin
      .from("app_announcements")
      .select("id,active,expires_at")
      .eq("advertising_request_id", request.id)
      .maybeSingle();
    if (existingError) throw existingError;
    if (existing?.active === true && (existing.expires_at === "infinity" || Date.parse(existing.expires_at) > Date.now())) {
      if (request.status !== "published") {
        await admin.from("advertising_requests").update({ status: "published" }).eq("id", request.id);
      }
      return Response.json({ published: true, already_published: true, announcement_id: existing.id }, { headers: cors });
    }

    const extension = request.flyer_path.split(".").pop()?.toLowerCase() ?? "";
    const mimeByExtension: Record<string, string> = {
      jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png", webp: "image/webp",
    };
    const contentType = mimeByExtension[extension];
    if (!contentType) {
      return Response.json({ error: "El flyer principal debe ser una imagen JPG, PNG o WEBP." }, { status: 422, headers: cors });
    }

    const { data: sourceFile, error: downloadError } = await admin.storage
      .from("advertiser-submissions")
      .download(request.flyer_path);
    if (downloadError || !sourceFile) {
      return Response.json({ error: "No se pudo recuperar el flyer privado aprobado." }, { status: 502, headers: cors });
    }

    const publicPath = `advertiser-campaigns/${request.id}/flyer.${extension}`;
    const { error: uploadError } = await admin.storage
      .from("app-announcements")
      .upload(publicPath, sourceFile, { contentType, upsert: true });
    if (uploadError) throw uploadError;
    const { data: publicAsset } = admin.storage.from("app-announcements").getPublicUrl(publicPath);

    const now = new Date();
    let expiresAt: string;
    let durationDays = 365;
    if (honorary) {
      expiresAt = "infinity";
    } else {
      if (!subscription.due_on) {
        return Response.json({ error: "La suscripción no tiene fecha de vencimiento." }, { status: 409, headers: cors });
      }
      const dueStart = Date.parse(`${subscription.due_on}T00:00:00-03:00`);
      const expiryMs = dueStart + 24 * 60 * 60 * 1000;
      expiresAt = new Date(expiryMs).toISOString();
      durationDays = Math.max(1, Math.min(365, Math.ceil((expiryMs - now.getTime()) / 86400000)));
    }

    const creatorId = subscription.created_by;
    if (!creatorId) {
      return Response.json({ error: "La solicitud no tiene administrador responsable registrado." }, { status: 409, headers: cors });
    }
    const title = (request.ad_title || `Publicidad de ${request.advertiser_name}`).trim().slice(0, 80);
    const description = (request.ad_description || request.notes || "").trim().slice(0, 300);
    const link = typeof request.website_url === "string" && request.website_url.startsWith("https://")
      ? request.website_url : null;
    const campaign = {
      title,
      body: description,
      image_url: publicAsset.publicUrl,
      link_url: link,
      active: true,
      created_by: creatorId,
      expires_at: expiresAt,
      advertiser_type: request.package_type === "national" ? "national" : "local",
      advertiser_name: request.advertiser_name,
      city: request.locality,
      province: request.province,
      whatsapp: request.whatsapp || request.phone,
      starts_at: now.toISOString(),
      duration_value: durationDays,
      duration_unit: "days",
      status: "active",
      media_type: "image",
      display_seconds: 10,
      price_ars: subscription.amount_ars,
      advertising_request_id: request.id,
    };

    let announcementId: string;
    if (existing?.id) {
      await admin.from("app_announcements")
        .update({ active: false, status: "paused" })
        .eq("id", existing.id);
      const { data: updated, error: updateError } = await admin
        .from("app_announcements")
        .update(campaign)
        .eq("id", existing.id)
        .select("id")
        .single();
      if (updateError) throw updateError;
      announcementId = updated.id;
    } else {
      const { data: inserted, error: insertError } = await admin
        .from("app_announcements")
        .insert(campaign)
        .select("id")
        .single();
      if (insertError) throw insertError;
      announcementId = inserted.id;
    }

    const { error: statusError } = await admin
      .from("advertising_requests")
      .update({ status: "published" })
      .eq("id", request.id);
    if (statusError) throw statusError;

    return Response.json({
      published: true,
      announcement_id: announcementId,
      expires_at: expiresAt,
      honorary,
    }, { headers: cors });
  } catch (error) {
    return Response.json({
      error: error instanceof Error ? error.message : "Error interno al publicar la campaña.",
    }, { status: 500, headers: cors });
  }
});
