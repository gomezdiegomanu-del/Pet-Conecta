import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";
const cors = {"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type, x-cron-secret","Access-Control-Allow-Methods":"POST, OPTIONS"};
function localDate(offsetDays=0):string {
  const p=new Intl.DateTimeFormat("en-CA",{timeZone:"America/Argentina/Cordoba",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date());
  const g=(t:string)=>p.find(x=>x.type===t)?.value??"";
  return new Date(Date.UTC(Number(g("year")),Number(g("month"))-1,Number(g("day"))+offsetDays)).toISOString().slice(0,10);
}
function esc(v:unknown):string{return String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]??c));}
function planLabel(c:string):string {
 const labels:Record<string,string>={vet_destacado:"Veterinaria Destacado",petshop_destacado:"PET SHOP Destacado",service_destacado:"Servicio Destacado",vet_premium:"Veterinaria Premium",petshop_premium:"PET SHOP Premium",service_premium:"Servicio Premium",vet_multisucursal:"Veterinaria Multisucursal",petshop_multisucursal:"PET SHOP Multisucursal",local:"Publicidad Local",regional:"Publicidad Regional",national:"Publicidad Nacional"};
 return labels[c]??c.replaceAll("_"," ");
}
function money(n:number):string{return new Intl.NumberFormat("es-AR",{style:"currency",currency:"ARS",maximumFractionDigits:0}).format(n);}
async function sendBrevo(key:string,sender:string,to:string,subject:string,html:string,text:string):Promise<string>{
 const r=await fetch("https://api.brevo.com/v3/smtp/email",{method:"POST",headers:{"api-key":key,"Content-Type":"application/json","accept":"application/json"},body:JSON.stringify({sender:{name:Deno.env.get("BREVO_SENDER_NAME")??"PET CONECTA",email:sender},to:[{email:to}],subject,htmlContent:html,textContent:text})});
 const d=await r.json().catch(()=>({}));
 if(!r.ok)throw new Error(d?.message??`Brevo HTTP ${r.status}`);
 return String(d?.messageId??"");
}
Deno.serve(async(req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="POST")return Response.json({error:"Method not allowed"},{status:405,headers:cors});
 try{
  const url=Deno.env.get("SUPABASE_URL")!;
  const keys=Deno.env.get("SUPABASE_SECRET_KEYS");
  const serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??(keys?JSON.parse(keys).default:"");
  if(!serviceKey)return Response.json({error:"Missing Supabase secret key"},{status:503,headers:cors});
  const admin=createClient(url,serviceKey);
  const {data:expected,error:secretError}=await admin.rpc("get_commercial_reminder_cron_secret");
  if(secretError||!expected||req.headers.get("x-cron-secret")!==expected)return Response.json({error:"Unauthorized"},{status:401,headers:cors});
  const {error:expiryError}=await admin.rpc("expire_commercial_subscriptions");
  if(expiryError)console.error("Subscription expiry check failed:",expiryError.message);
  const brevoKey=Deno.env.get("BREVO_API_KEY");
  if(!brevoKey)return Response.json({error:"Falta configurar BREVO_API_KEY en Supabase Edge Function Secrets.",expired_check:expiryError?"warning":"ok"},{status:503,headers:cors});
  if(new URL(req.url).searchParams.get("health_check")==="true"){
   const mpRaw=Deno.env.get("MERCADO_PAGO_ACCESS_TOKEN")??"";
   const mpToken=mpRaw.replace(/^Bearer\\s+/i,"").trim();
   if(!mpToken)return Response.json({ok:false,brevo:{configured:true,valid:null},mercado_pago:{configured:false,valid:false}},{status:503,headers:cors});
   const sender=Deno.env.get("BREVO_SENDER_EMAIL")??"petconecta7@gmail.com";
   const [brevoCheck,mpCheck]=await Promise.all([
    fetch("https://api.brevo.com/v3/smtp/email",{method:"POST",headers:{"api-key":brevoKey,"Content-Type":"application/json","accept":"application/json"},body:JSON.stringify({sender:{name:Deno.env.get("BREVO_SENDER_NAME")??"PET CONECTA",email:sender},to:[],subject:"PET CONECTA health check",htmlContent:"test"})})
      .then(async r=>{const d=await r.json().catch(()=>({}));return {valid:r.status===400||r.status===422,status:r.status,message:String(d.message??d.code??"").slice(0,240)}}).catch(()=>({valid:false,status:0,message:"network_error"})),
    fetch("https://api.mercadopago.com/checkout/preferences",{method:"POST",headers:{Authorization:"Bearer "+mpToken,"Content-Type":"application/json"},body:JSON.stringify({items:[]})})
      .then(async r=>{const d=await r.json().catch(()=>({}));return {valid:r.status===400||r.status===422,status:r.status,message:String(d.message??d.error??d.cause?.[0]?.description??"").slice(0,240)}}).catch(()=>({valid:false,status:0,message:"network_error"}))
   ]);
   const tokenFormat=mpToken.startsWith("APP_USR-")?"APP_USR":mpToken.startsWith("TEST-")?"TEST":"other";
   return Response.json({ok:brevoCheck.valid&&mpCheck.valid,brevo:brevoCheck,mercado_pago:{...mpCheck,token_format:tokenFormat,had_bearer_prefix:mpRaw!==mpToken}},{status:brevoCheck.valid&&mpCheck.valid?200:502,headers:cors});
  }
  const sender=Deno.env.get("BREVO_SENDER_EMAIL")??"petconecta7@gmail.com";
  const today=localDate(0),threeDays=localDate(3),yesterday=localDate(-1);
  const {data:subs,error:listError}=await admin.from("commercial_subscriptions").select("id,business_id,advertising_request_id,plan_code,pending_plan_code,amount_ars,pending_amount_ars,initial_payment_ars,status,due_on,honorary_medal").in("status",["active","blocked"]);
  if(listError)throw listError;
  let sent=0,skipped=0;const failures:string[]=[];
  for(const sub of subs??[]){
   if(sub.honorary_medal||Number(sub.pending_amount_ars??sub.initial_payment_ars??sub.amount_ars)<=0||!sub.due_on){skipped++;continue;}
   let type:"three_days_before"|"due_today"|"blocked"|null=null;
   if(sub.status==="active"&&sub.due_on===threeDays)type="three_days_before";
   if(sub.status==="active"&&sub.due_on===today)type="due_today";
   if(sub.status==="blocked"&&sub.due_on===yesterday)type="blocked";
   if(!type)continue;
   let recipient="",contact="",businessName="tu comercio";
   if(sub.business_id){
    const {data:b,error}=await admin.from("businesses").select("name,email,owner_id").eq("id",sub.business_id).maybeSingle();
    if(error){failures.push(`${sub.id}: ${error.message}`);continue;}
    if(!b){skipped++;continue;}
    recipient=b.email??"";contact=b.name??"";businessName=b.name??businessName;
    if(!recipient&&b.owner_id){const {data:u}=await admin.auth.admin.getUserById(b.owner_id);recipient=u?.user?.email??"";contact=u?.user?.user_metadata?.full_name??contact;}
   }else if(sub.advertising_request_id){
    const {data:a,error}=await admin.from("advertising_requests").select("advertiser_name,contact_name,contact_email,honorary_medal").eq("id",sub.advertising_request_id).maybeSingle();
    if(error){failures.push(`${sub.id}: ${error.message}`);continue;}
    if(!a||a.honorary_medal){skipped++;continue;}
    recipient=a.contact_email;contact=a.contact_name;businessName=a.advertiser_name??"tu auspicio";
   }
   if(!recipient||!recipient.includes("@")){skipped++;continue;}
   const {data:claim,error:claimError}=await admin.rpc("claim_commercial_reminder",{p_subscription_id:sub.id,p_reminder_type:type,p_due_on:sub.due_on,p_recipient_email:recipient});
   if(claimError){failures.push(`${sub.id}: ${claimError.message}`);continue;}
   if(!claim){skipped++;continue;}
   const plan=planLabel(sub.pending_plan_code??sub.plan_code),amount=Number(sub.pending_amount_ars??sub.initial_payment_ars??sub.amount_ars);
   const due=new Date(`${sub.due_on}T12:00:00-03:00`).toLocaleDateString("es-AR",{timeZone:"America/Argentina/Cordoba"});
   let title="",message="";
   if(type==="three_days_before"){title="Tu cuota vence en 3 días";message=`Te recordamos que el plan ${plan} de ${businessName} vence el ${due}. Para mantener todos los beneficios activos, realizá el pago de ${money(amount)} antes del vencimiento.`;}
   else if(type==="due_today"){title="Hoy vence tu cuota de PET CONECTA";message=`Hoy, ${due}, vence la cuota de tu plan ${plan} de ${businessName}. El importe a abonar es ${money(amount)}. Si ya pagaste, podés ignorar este aviso.`;}
   else{title="Tu plan fue pausado por falta de pago";message=`El período de tu plan ${plan} de ${businessName} venció el ${due}. Los beneficios y la publicación quedaron pausados hasta que se acredite el pago de ${money(amount)}.`;}
   const greeting=contact?`Hola ${esc(contact)},`:"Hola,";
   const html=`<div style="font-family:Arial,sans-serif;color:#24342D;line-height:1.6;max-width:600px;margin:auto"><h2 style="color:#174B3A">PET CONECTA</h2><p>${greeting}</p><h3>${esc(title)}</h3><p>${esc(message)}</p><p>Podés gestionar tu plan y el pago desde PET CONECTA.</p><p><a href="https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html" style="background:#23845B;color:#fff;padding:12px 18px;text-decoration:none;border-radius:6px;display:inline-block">Ver planes y pagos</a></p><p>Gracias por acompañar a PET CONECTA.</p></div>`;
   const plain=`${title}\n\n${message}\n\nGestioná tu plan: https://gomezdiegomanu-del.github.io/Pet-Conecta/asociarse.html\n\nPET CONECTA`;
   try{
    const messageId=await sendBrevo(brevoKey,sender,recipient,`PET CONECTA | ${title}`,html,plain);
    await admin.from("commercial_reminder_logs").update({status:"sent",provider_message_id:messageId,sent_at:new Date().toISOString(),last_error:null,updated_at:new Date().toISOString()}).eq("id",claim);
    sent++;
   }catch(e){
    const detail=e instanceof Error?e.message:"Error de envío";
    await admin.from("commercial_reminder_logs").update({status:"failed",last_error:detail.slice(0,1000),updated_at:new Date().toISOString()}).eq("id",claim);
    failures.push(`${sub.id}: ${detail}`);
   }
  }
  return Response.json({ok:failures.length===0,today,sent,skipped,failures,sms_enabled:false},{status:200,headers:cors});
 }catch(e){console.error("Commercial reminders error:",e);return Response.json({error:e instanceof Error?e.message:"Internal error"},{status:500,headers:cors});}
});
