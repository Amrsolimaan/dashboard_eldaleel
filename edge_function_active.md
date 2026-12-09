import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";



const corsHeaders = {

&#x20; "Access-Control-Allow-Origin": "\*",

&#x20; "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",

};



serve(async (req) => {

&#x20; if (req.method === "OPTIONS") {

&#x20;   return new Response("ok", { headers: corsHeaders });

&#x20; }



&#x20; try {

&#x20;   const supabase = createClient(

&#x20;     Deno.env.get("SUPABASE\_URL")!,

&#x20;     Deno.env.get("SUPABASE\_SERVICE\_ROLE\_KEY")!

&#x20;   );



&#x20;   const body = await req.json();



&#x20;   // يقرأ camelCase و snake\_case الاتنين

&#x20;   const key\_hash = body.keyHash ?? body.key\_hash;

&#x20;   const hw\_fingerprint = body.hwFingerprint ?? body.hw\_fingerprint;

&#x20;   const app\_version = body.appVersion ?? body.app\_version ?? 'unknown';



&#x20;   // تحقق من البيانات الأساسية

&#x20;   if (!key\_hash || !hw\_fingerprint) {

&#x20;     return new Response(

&#x20;       JSON.stringify({ success: false, error\_code: "INVALID\_REQUEST" }),

&#x20;       { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 400 }

&#x20;     );

&#x20;   }



&#x20;   // دور على الـ key

&#x20;   const { data: license, error } = await supabase

&#x20;     .from("licenses")

&#x20;     .select("\*")

&#x20;     .eq("key\_hash", key\_hash)

&#x20;     .single();



&#x20;   if (error || !license) {

&#x20;     return new Response(

&#x20;       JSON.stringify({ success: false, error\_code: "INVALID\_KEY" }),

&#x20;       { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 400 }

&#x20;     );

&#x20;   }



&#x20;   // لو REVOKED

&#x20;   if (license.status === "REVOKED") {

&#x20;     return new Response(

&#x20;       JSON.stringify({ success: false, error\_code: "KEY\_REVOKED" }),

&#x20;       { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 400 }

&#x20;     );

&#x20;   }



&#x20;   // لو ACTIVE — تحقق من نفس الجهاز

&#x20;   if (license.status === "ACTIVE") {

&#x20;     if (license.hw\_fingerprint === hw\_fingerprint) {

&#x20;       // نفس الجهاز = إعادة تفعيل مسموح

&#x20;       return new Response(

&#x20;         JSON.stringify({

&#x20;           success: true,

&#x20;           licenseId: license.id,

&#x20;           customerName: license.customer\_name,

&#x20;           activatedAt: license.activated\_at,

&#x20;           expiresAt: license.expires\_at,

&#x20;           reactivated: true,

&#x20;         }),

&#x20;         { headers: { ...corsHeaders, "Content-Type": "application/json" } }

&#x20;       );

&#x20;     } else {

&#x20;       return new Response(

&#x20;         JSON.stringify({ success: false, error\_code: "HW\_MISMATCH" }),

&#x20;         { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 400 }

&#x20;       );

&#x20;     }

&#x20;   }



&#x20;   // UNUSED — فعّل

&#x20;   const { error: updateError } = await supabase

&#x20;     .from("licenses")

&#x20;     .update({

&#x20;       status: "ACTIVE",

&#x20;       hw\_fingerprint: hw\_fingerprint,

&#x20;       activated\_at: new Date().toISOString(),

&#x20;       product\_version: app\_version,

&#x20;     })

&#x20;     .eq("id", license.id)

&#x20;     .eq("status", "UNUSED");



&#x20;   if (updateError) {

&#x20;     return new Response(

&#x20;       JSON.stringify({ success: false, error\_code: "SERVER\_ERROR" }),

&#x20;       { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 500 }

&#x20;     );

&#x20;   }



&#x20;   // سجّل في activation\_history

&#x20;   await supabase.from("activation\_history").insert({

&#x20;     license\_id: license.id,

&#x20;     hw\_fingerprint: hw\_fingerprint,

&#x20;     ip\_address: req.headers.get("x-forwarded-for") ?? "unknown",

&#x20;     app\_version: app\_version,

&#x20;     reactivation\_reason: "FIRST\_ACTIVATION",

&#x20;     is\_new\_device: true,

&#x20;   }).then(() => {}).catch(() => {});



&#x20;   return new Response(

&#x20;     JSON.stringify({

&#x20;       success: true,

&#x20;       licenseId: license.id,

&#x20;       customerName: license.customer\_name,

&#x20;       activatedAt: new Date().toISOString(),

&#x20;       expiresAt: license.expires\_at,

&#x20;       reactivated: false,

&#x20;     }),

&#x20;     { headers: { ...corsHeaders, "Content-Type": "application/json" } }

&#x20;   );



&#x20; } catch (err) {

&#x20;   return new Response(

&#x20;     JSON.stringify({ success: false, error\_code: "SERVER\_ERROR" }),

&#x20;     { headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 500 }

&#x20;   );

&#x20; }

});

