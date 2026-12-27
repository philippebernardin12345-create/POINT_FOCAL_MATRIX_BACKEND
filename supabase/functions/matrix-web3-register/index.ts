import { createClient } from "npm:@supabase/supabase-js@2.120.0";
const json = (status: number, body: unknown, origin: string) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": origin, "Vary": "Origin", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-retry-count, traceparent, tracestate, baggage", "Access-Control-Allow-Methods": "POST, OPTIONS" }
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
    // Provider identity is server-returned, not editable user metadata.
    // This is only a preliminary gate, not proof of the current session method.
    const identities = (user.identities ?? []).filter(identity => identity.provider === "web3");
    const verified = identities.filter(identity => {
      const data = identity.identity_data;
      const claims = data?.custom_claims;
      if (!claims || typeof claims !== "object") return false;
      const address = claims.address;
      return typeof address === "string" && /^0x[0-9a-f]{40}$/i.test(address) &&
        claims.chain === "ethereum" && String(claims.network) === "56" &&
        claims.domain === new URL(allowed).hostname &&
        typeof data?.sub === "string" && data.sub.toLowerCase() === "web3:ethereum:" + address.toLowerCase();
    });
    if (verified.length !== 1)
      return json(403,{success:false,code:"VERIFIED_BSC_IDENTITY_REQUIRED"},origin);
    const reader = req.body?.getReader();
    if (!reader) return json(400,{success:false},origin);
    const decoder = new TextDecoder();
    let raw = "", size = 0;
    while (true) {
      const {done,value} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 8192) { await reader.cancel(); return json(413,{success:false},origin); }
      raw += decoder.decode(value,{stream:true});
    }
    raw += decoder.decode();
    const body = JSON.parse(raw);
    if (!body || typeof body !== "object" || Array.isArray(body)) return json(400,{success:false},origin);
    if (typeof body.displayName !== "string" || !body.displayName.trim() || body.displayName.length > 80 ||
        typeof body.invitationCode !== "string" || !(/^[A-F0-9]{8}$/.test(body.invitationCode) || /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(body.invitationCode)) ||
        typeof body.captchaToken !== "string" || !body.captchaToken || body.captchaToken.length > 2048)
      return json(400,{success:false},origin);
    const response = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method:"POST", body:new URLSearchParams({secret,response:body.captchaToken})
    });
    const result = await response.json();
    if (!response.ok || result.success !== true || result.hostname !== new URL(allowed).hostname || result.action !== "matrix_register")
      return json(403,{success:false},origin);
    const {data: claimsData,error: claimsError} = await client.auth.getClaims(token);
    const claims = claimsData?.claims;
    const sid = claims?.session_id;
    if (claimsError || claims?.sub !== user.id || typeof sid !== "string" || !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(sid))
      return json(401,{success:false,code:"INVALID_WEB3_SESSION"},origin);
    const serverKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!serverKey) return json(503,{success:false,code:"SERVER_NOT_CONFIGURED"},origin);
    const server = createClient(url,serverKey,{auth:{persistSession:false,autoRefreshToken:false}});
    const {data:memberId,error:registrationError} = await server.rpc("matrix_register_verified_test",{p_user:user.id,p_session:sid,p_name:body.displayName.trim(),p_invitation:body.invitationCode});
    if (registrationError) {
      const code = registrationError.message;
      if (code === "IDENTITY_ALREADY_REGISTERED") return json(409,{success:false,code},origin);
      if (code === "INVALID_INVITATION") return json(400,{success:false,code},origin);
      if (code === "INVALID_WEB3_SESSION" || code === "INVALID_WEB3_IDENTITY") return json(403,{success:false,code},origin);
      return json(500,{success:false,code:"REGISTRATION_FAILED"},origin);
    }
    return json(200,{success:true,memberId},origin);
  } catch {
    return json(400,{success:false},origin);
  }
});
