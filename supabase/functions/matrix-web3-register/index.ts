import { createClient } from "npm:@supabase/supabase-js@2";
const json = (status: number, body: unknown, origin: string) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": origin, "Vary": "Origin", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" }
});
Deno.serve(async (req) => {
  const origin = req.headers.get("origin") ?? "";
  const allowed = Deno.env.get("MATRIX_WEB3_ORIGIN");
  if (!allowed || origin !== allowed) return json(403, {success:false}, "");
  if (req.method === "OPTIONS") return new Response(null, {status:204, headers:json(200,{},origin).headers});
  if (req.method !== "POST") return json(405,{success:false},origin);
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const key = Deno.env.get("SUPABASE_ANON_KEY");
    const secret = Deno.env.get("TURNSTILE_SECRET_KEY");
    if (!url || !key || !secret) return json(503,{success:false},origin);
    const token = req.headers.get("authorization")?.match(/^Bearer (\S+)$/i)?.[1];
    if (!token) return json(401,{success:false},origin);
    const client = createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
    const {data:{user},error} = await client.auth.getUser(token);
    if (error || !user) return json(401,{success:false},origin);
    const body = await req.json();
    if (typeof body.displayName !== "string" || !body.displayName.trim() || body.displayName.length > 80 ||
        typeof body.invitationCode !== "string" || !/^[A-F0-9]{8}$/.test(body.invitationCode) ||
        typeof body.captchaToken !== "string" || !body.captchaToken || body.captchaToken.length > 2048)
      return json(400,{success:false},origin);
    const response = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method:"POST", body:new URLSearchParams({secret,response:body.captchaToken})
    });
    const result = await response.json();
    if (!response.ok || result.success !== true || result.hostname !== new URL(allowed).hostname || result.action !== "matrix_register")
      return json(403,{success:false},origin);
    // Intentionally fail closed until verified Web3 identity extraction,
    // rate limiting and atomic profile creation are implemented and tested.
    return json(503,{success:false,code:"WEB3_REGISTRATION_NOT_ENABLED"},origin);
  } catch {
    return json(400,{success:false},origin);
  }
});
