// supabase/functions/check/index.ts

//

// Licensing startup check with server-issued 3-day trials.

//

// Response contract used by the Flutter client:

// - ACTIVATED: real license found for this hardware fingerprint.

// - TRIAL\_ACTIVE: no real license, but this device has a valid trial.

// - TRIAL\_EXPIRED: this device's trial ended; activation is required.

// - NEEDS\_KEY: no active license/trial; show activation + trial choices.

// - REVOKED / EXPIRED / SERVER\_ERROR: terminal or retryable failures.

//

// License Entitlement Control (plan\_control.md §7, plan\_per\_con.md Phase 0):

// - Every ACTIVATED / TRIAL\_ACTIVE response now carries a `permissions` block

//   (schema\_version + version + granted\_keys + signature) plus

//   `permissions\_updated\_at`.

// - The block is SIGNED server-side with the same shared secret the Dart

//   client uses for request signing (SHA256("ElD4al33lP0S") truncated to 32

//   hex), so the client can detect a tampered/forged entitlement set

//   (plan\_control.md §7.3). This closes the previously-unsigned /check hole

//   (plan\_control.md §14.1).

// - Canonical signed form (shared with the client and the Dashboard):

//     "schema\_version=<v>|version=<n>|keys=<sorted,comma,list>"

//   with granted\_keys sorted alphabetically before joining.

// - Legacy licenses (permissions\_version = 0 / permissions NULL) are served

//   the FULL catalog as a signed block — the read-time half of the "old

//   licenses stay fully open" backfill decision (plan\_control.md §11.1).



import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";



const corsHeaders = {

&#x20; "Access-Control-Allow-Origin": "\*",

&#x20; "Access-Control-Allow-Headers":

&#x20;   "authorization, x-client-info, apikey, content-type",

};



type CheckBody = {

&#x20; hw\_fingerprint?: string;

&#x20; app\_version?: string;

&#x20; start\_trial?: boolean;

};



// -----------------------------------------------------------------------------

// License Entitlement Control — shared catalog \& signing (plan\_control.md §4)

// -----------------------------------------------------------------------------



/// Current shape of the entitlement key catalog. Bump when the key set

/// changes (plan\_control.md §4.4). Must match the Dashboard and the Dart

/// client's `EntitlementKeys` exactly.

const PERMISSIONS\_SCHEMA\_VERSION = 1;



/// The complete entitlement-key catalog (plan\_control.md §4): the 11 main-page

/// keys plus the 8 settings sub-tab keys and the 2 reports sub-tab keys.

const ALL\_ENTITLEMENT\_KEYS: string\[] = \[

&#x20; // Main-page keys (plan\_control.md §4.1)

&#x20; "pos",

&#x20; "products",

&#x20; "inventory",

&#x20; "suppliers",

&#x20; "shifts",

&#x20; "employees",

&#x20; "payroll",

&#x20; "customers",

&#x20; "offers",

&#x20; "reports",

&#x20; "settings",

&#x20; // Settings sub-tab keys (plan\_control.md §4.2)

&#x20; "settings.restaurant",

&#x20; "settings.employees",

&#x20; "settings.financial",

&#x20; "settings.permissions",

&#x20; "settings.system",

&#x20; "settings.inventory",

&#x20; "settings.suppliers",

&#x20; "settings.fingerprint",

&#x20; // Reports sub-tab keys (plan\_control.md §4.3)

&#x20; "reports.employee",

&#x20; "reports.expenses",

];



/// Shared HMAC secret — derived exactly like the Dart client's

/// `LicenseApiService.\_appSecret` and `backup-metadata/index.ts`'s

/// `getAppSecret()`: SHA256("ElD4al33lP0S") truncated to 32 hex chars.

async function getAppSecret(): Promise<string> {

&#x20; const literal = "ElD4al33lP0S";

&#x20; const digest = await crypto.subtle.digest(

&#x20;   "SHA-256",

&#x20;   new TextEncoder().encode(literal),

&#x20; );

&#x20; const hex = Array.from(new Uint8Array(digest))

&#x20;   .map((b) => b.toString(16).padStart(2, "0"))

&#x20;   .join("");

&#x20; return hex.substring(0, 32);

}



async function hmacSha256Hex(input: string, key: string): Promise<string> {

&#x20; const cryptoKey = await crypto.subtle.importKey(

&#x20;   "raw",

&#x20;   new TextEncoder().encode(key),

&#x20;   { name: "HMAC", hash: "SHA-256" },

&#x20;   false,

&#x20;   \["sign"],

&#x20; );

&#x20; const signature = await crypto.subtle.sign(

&#x20;   "HMAC",

&#x20;   cryptoKey,

&#x20;   new TextEncoder().encode(input),

&#x20; );

&#x20; return Array.from(new Uint8Array(signature))

&#x20;   .map((b) => b.toString(16).padStart(2, "0"))

&#x20;   .join("");

}



/// Constant-time string compare — same rationale as the Dart client's

/// `\_constantTimeEquals` in license\_storage\_service.dart.

function constantTimeEquals(a: string, b: string): boolean {

&#x20; if (a.length !== b.length) return false;

&#x20; let mismatch = 0;

&#x20; for (let i = 0; i < a.length; i++) {

&#x20;   mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i);

&#x20; }

&#x20; return mismatch === 0;

}



/// Canonical string covered by the HMAC signature

/// (plan\_control.md §7.3): keys sorted alphabetically, joined by ",".

function canonicalPermissions(

&#x20; schemaVersion: number,

&#x20; version: number,

&#x20; grantedKeys: string\[],

): string {

&#x20; const sorted = \[...grantedKeys].sort();

&#x20; return `schema\_version=${schemaVersion}|version=${version}|keys=${sorted.join(",")}`;

}



/// Signs an entitlement block server-side and returns the wire shape sent to

/// the client (plan\_control.md §7). The signature covers the canonical form,

/// so any tampering with schema\_version/version/granted\_keys invalidates it.

async function signPermissionsBlock(

&#x20; schemaVersion: number,

&#x20; version: number,

&#x20; grantedKeys: string\[],

): Promise<{

&#x20; schema\_version: number;

&#x20; version: number;

&#x20; granted\_keys: string\[];

&#x20; signature: string;

}> {

&#x20; const canonical = canonicalPermissions(schemaVersion, version, grantedKeys);

&#x20; const signature = await hmacSha256Hex(canonical, await getAppSecret());

&#x20; return {

&#x20;   schema\_version: schemaVersion,

&#x20;   version,

&#x20;   granted\_keys: grantedKeys,

&#x20;   signature,

&#x20; };

}



serve(async (req) => {

&#x20; if (req.method === "OPTIONS") {

&#x20;   return new Response("ok", { headers: corsHeaders });

&#x20; }



&#x20; try {

&#x20;   const body = (await req.json()) as CheckBody;

&#x20;   const hwFingerprint = body.hw\_fingerprint?.trim();

&#x20;   if (!hwFingerprint) {

&#x20;     return json({ status: "SERVER\_ERROR", message: "MISSING\_HW" }, 400);

&#x20;   }



&#x20;   const supabase = createClient(

&#x20;     Deno.env.get("SUPABASE\_URL") ?? "",

&#x20;     Deno.env.get("SUPABASE\_SERVICE\_ROLE\_KEY") ?? "",

&#x20;     { auth: { persistSession: false } },

&#x20;   );



&#x20;   const license = await findLicense(supabase, hwFingerprint);

&#x20;   if (license.kind === "error") {

&#x20;     return json({ status: "SERVER\_ERROR", message: license.message }, 500);

&#x20;   }

&#x20;   if (license.kind === "found") {

&#x20;     const row = license.row;

&#x20;     if (row.status === "REVOKED") {

&#x20;       return json({ status: "REVOKED" });

&#x20;     }

&#x20;     if (row.expires\_at \&\& Date.parse(row.expires\_at) < Date.now()) {

&#x20;       return json({ status: "EXPIRED" });

&#x20;     }

&#x20;     await supabase.from("activation\_history").insert({

&#x20;       license\_id: row.id,

&#x20;       hw\_fingerprint: hwFingerprint,

&#x20;       app\_version: body.app\_version ?? null,

&#x20;       reactivation\_reason: "AUTO\_CHECK",

&#x20;     });

&#x20;     const entitlement = await signedPermissionsForLicense(row);

&#x20;     return json({

&#x20;       status: "ACTIVATED",

&#x20;       customer\_name: row.customer\_name,

&#x20;       expires\_at: row.expires\_at,

&#x20;       permissions: entitlement.permissions,

&#x20;       permissions\_updated\_at: entitlement.permissions\_updated\_at,

&#x20;     });

&#x20;   }



&#x20;   const trial = await findOrCreateTrial(

&#x20;     supabase,

&#x20;     hwFingerprint,

&#x20;     body.app\_version ?? null,

&#x20;     body.start\_trial === true,

&#x20;   );

&#x20;   if (trial.kind === "error") {

&#x20;     return json({ status: "NEEDS\_KEY", message: trial.message });

&#x20;   }

&#x20;   if (trial.kind === "missing") {

&#x20;     return json({

&#x20;       status: "NEEDS\_KEY",

&#x20;       message: "الجهاز غير مسجل - اختر التجربة المجانية أو أدخل رمز التفعيل",

&#x20;     });

&#x20;   }



&#x20;   if (trial.row.status !== "ACTIVE" ||

&#x20;       Date.parse(trial.row.expires\_at) < Date.now()) {

&#x20;     return json({

&#x20;       status: "TRIAL\_EXPIRED",

&#x20;       trial\_started\_at: trial.row.started\_at,

&#x20;       trial\_expires\_at: trial.row.expires\_at,

&#x20;     });

&#x20;   }



&#x20;   const trialEntitlement = await signedTrialPermissions();

&#x20;   return json({

&#x20;     status: "TRIAL\_ACTIVE",

&#x20;     trial\_started\_at: trial.row.started\_at,

&#x20;     trial\_expires\_at: trial.row.expires\_at,

&#x20;     permissions: trialEntitlement.permissions,

&#x20;     permissions\_updated\_at: trialEntitlement.permissions\_updated\_at,

&#x20;   });

&#x20; } catch (error) {

&#x20;   return json(

&#x20;     { status: "SERVER\_ERROR", message: String(error) },

&#x20;     500,

&#x20;   );

&#x20; }

});



async function findLicense(

&#x20; supabase: ReturnType<typeof createClient>,

&#x20; hwFingerprint: string,

) {

&#x20; const { data, error } = await supabase

&#x20;   .from("licenses")

&#x20;   .select(

&#x20;     "id,status,customer\_name,expires\_at,permissions,permissions\_version,permissions\_updated\_at",

&#x20;   )

&#x20;   .eq("hw\_fingerprint", hwFingerprint)

&#x20;   .maybeSingle();



&#x20; if (error) return { kind: "error" as const, message: error.message };

&#x20; if (!data) return { kind: "missing" as const };

&#x20; return { kind: "found" as const, row: data };

}



/// Resolves the effective entitlement block for an ACTIVATED license row and

/// signs it. `permissions\_version` = 0 / NULL `permissions` means the license

/// predates the entitlement system → served the FULL catalog (plan\_control.md

/// §11.1 read-time backfill). Any valid stored block is passed through, served

/// at the DB column's authoritative version.

async function signedPermissionsForLicense(

&#x20; row: Record<string, unknown>,

): Promise<{

&#x20; permissions: {

&#x20;   schema\_version: number;

&#x20;   version: number;

&#x20;   granted\_keys: string\[];

&#x20;   signature: string;

&#x20; };

&#x20; permissions\_updated\_at: string | null;

}> {

&#x20; const stored = row.permissions as {

&#x20;   schema\_version?: number;

&#x20;   version?: number;

&#x20;   granted\_keys?: string\[];

&#x20; } | null;

&#x20; // PostgREST serializes bigint as JSON number; anything absent → 0.

&#x20; const permissionsVersion =

&#x20;   typeof row.permissions\_version === "number" ? row.permissions\_version : 0;



&#x20; // Legacy license (no explicit entitlements yet) → full catalog.

&#x20; if (

&#x20;   !stored ||

&#x20;   !Array.isArray(stored.granted\_keys) ||

&#x20;   permissionsVersion === 0

&#x20; ) {

&#x20;   const block = await signPermissionsBlock(

&#x20;     PERMISSIONS\_SCHEMA\_VERSION,

&#x20;     permissionsVersion,

&#x20;     ALL\_ENTITLEMENT\_KEYS,

&#x20;   );

&#x20;   return { permissions: block, permissions\_updated\_at: null };

&#x20; }



&#x20; // The DB column is the authoritative monotonic version (the Dashboard bumps

&#x20; // it on every edit); the stored block's own `version` field is informational.

&#x20; // Serving the column value keeps the client's version-compare

&#x20; // (plan\_control.md §10.2) aligned with what the Dashboard actually wrote.

&#x20; const schemaVersion = stored.schema\_version ?? PERMISSIONS\_SCHEMA\_VERSION;

&#x20; const version = permissionsVersion;

&#x20; const grantedKeys = stored.granted\_keys;

&#x20; const block = await signPermissionsBlock(schemaVersion, version, grantedKeys);

&#x20; const updatedAt =

&#x20;   typeof row.permissions\_updated\_at === "string"

&#x20;     ? row.permissions\_updated\_at

&#x20;     : null;

&#x20; return { permissions: block, permissions\_updated\_at: updatedAt };

}



/// Builds the signed full-catalog block for an active trial (plan\_control.md

/// §15.2 default: trial = all keys).

async function signedTrialPermissions(): Promise<{

&#x20; permissions: {

&#x20;   schema\_version: number;

&#x20;   version: number;

&#x20;   granted\_keys: string\[];

&#x20;   signature: string;

&#x20; };

&#x20; permissions\_updated\_at: null;

}> {

&#x20; const block = await signPermissionsBlock(

&#x20;   PERMISSIONS\_SCHEMA\_VERSION,

&#x20;   0,

&#x20;   ALL\_ENTITLEMENT\_KEYS,

&#x20; );

&#x20; return { permissions: block, permissions\_updated\_at: null };

}



async function findOrCreateTrial(

&#x20; supabase: ReturnType<typeof createClient>,

&#x20; hwFingerprint: string,

&#x20; appVersion: string | null,

&#x20; shouldStartTrial: boolean,

) {

&#x20; const existing = await supabase

&#x20;   .from("license\_trials")

&#x20;   .select("status,started\_at,expires\_at")

&#x20;   .eq("hw\_fingerprint", hwFingerprint)

&#x20;   .maybeSingle();



&#x20; if (existing.error) {

&#x20;   return { kind: "error" as const, message: existing.error.message };

&#x20; }



&#x20; if (existing.data) {

&#x20;   await supabase

&#x20;     .from("license\_trials")

&#x20;     .update({ last\_check\_at: new Date().toISOString() })

&#x20;     .eq("hw\_fingerprint", hwFingerprint);

&#x20;   return { kind: "ok" as const, row: existing.data };

&#x20; }



&#x20; if (!shouldStartTrial) {

&#x20;   return { kind: "missing" as const };

&#x20; }



&#x20; const now = new Date();

&#x20; const expires = new Date(now.getTime() + 3 \* 24 \* 60 \* 60 \* 1000);

&#x20; const inserted = await supabase

&#x20;   .from("license\_trials")

&#x20;   .insert({

&#x20;     hw\_fingerprint: hwFingerprint,

&#x20;     app\_version: appVersion,

&#x20;     started\_at: now.toISOString(),

&#x20;     expires\_at: expires.toISOString(),

&#x20;     last\_check\_at: now.toISOString(),

&#x20;   })

&#x20;   .select("status,started\_at,expires\_at")

&#x20;   .single();



&#x20; if (inserted.error) {

&#x20;   return { kind: "error" as const, message: inserted.error.message };

&#x20; }



&#x20; return { kind: "ok" as const, row: inserted.data };

}



function json(body: unknown, status = 200) {

&#x20; return new Response(JSON.stringify(body), {

&#x20;   status,

&#x20;   headers: {

&#x20;     ...corsHeaders,

&#x20;     "Content-Type": "application/json",

&#x20;   },

&#x20; });

}

