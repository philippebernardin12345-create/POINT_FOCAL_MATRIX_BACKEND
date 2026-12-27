import express from "express";
import cors from "cors";
import helmet from "helmet";
import { env } from "./config/env.js";
import { healthRouter } from "./routes/health.js";

import { platformLinkRouter } from "./routes/platform-link.js";

export const app = express();

app.disable("x-powered-by");
app.use(helmet());
app.use(cors({
  origin: env.FRONTEND_ORIGIN,
  methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
  allowedHeaders: ["Content-Type", "Authorization"]
}));
app.use(express.json({ limit: "1mb" }));

app.get("/", (_req, res) => {
  res.status(200).json({
    name: "POINT FOCAL MATRIX API",
    message: "API is running. Use /api/health for service status."
  });
});

app.use(`${env.API_PREFIX}/health`, healthRouter);
app.use(`${env.API_PREFIX}/platform-link`, platformLinkRouter);

app.get(`${env.API_PREFIX}/me`, async (req, res) => {
  res.set("Cache-Control", "no-store");
  const authorization = req.get("Authorization");
  if (!authorization || !/^Bearer [^\s]+$/.test(authorization)) {
    res.status(401).json({ success: false, error: "AUTH_REQUIRED" }); return;
  }
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key || !key.startsWith("sb_publishable_")) {
    res.status(503).json({ success: false, error: "SERVICE_NOT_CONFIGURED" }); return;
  }
  try {
    const base = new URL(url);
    if (base.protocol !== "https:") throw new Error("Invalid configuration");
    const headers = { apikey: key, Authorization: authorization };
    const auth = await fetch(new URL("/auth/v1/user", base), { headers, signal: AbortSignal.timeout(8000) });
    if (!auth.ok) { res.status(auth.status === 401 || auth.status === 403 ? 401 : 503).json({ success: false, error: "SESSION_VERIFICATION_FAILED" }); return; }
    const user = await auth.json() as { id?: string };
    if (!user.id || !/^[0-9a-f-]{36}$/i.test(user.id)) { res.status(401).json({ success: false, error: "INVALID_SESSION" }); return; }
    const endpoint = new URL("/rest/v1/member_profiles", base);
    endpoint.searchParams.set("id", "eq." + user.id);
    endpoint.searchParams.set("select", "display_name,member_code,account_status");
    const profile = await fetch(endpoint, { headers, signal: AbortSignal.timeout(8000) });
    if (!profile.ok) { res.status(503).json({ success: false, error: "PROFILE_UNAVAILABLE" }); return; }
    const rows = await profile.json() as unknown[];
    if (!Array.isArray(rows) || rows.length !== 1) { res.status(404).json({ success: false, error: "PROFILE_NOT_FOUND" }); return; }
    res.json({ success: true, profile: rows[0] });
  } catch {
    res.status(503).json({ success: false, error: "SERVICE_UNAVAILABLE" });
  }
});

app.use((_req, res) => {
  res.status(404).json({
    success: false,
    error: {
      code: "ROUTE_NOT_FOUND",
      message: "The requested API route does not exist."
    }
  });
});

app.use((error: unknown, _req: express.Request, res: express.Response, _next: express.NextFunction) => {
  console.error("Unhandled API error:", error);
  res.status(500).json({
    success: false,
    error: {
      code: "INTERNAL_SERVER_ERROR",
      message: "An unexpected server error occurred."
    }
  });
});
