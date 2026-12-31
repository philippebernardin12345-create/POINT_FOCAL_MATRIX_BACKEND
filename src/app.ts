import express from "express";
import cors from "cors";
import helmet from "helmet";
import { env } from "./config/env.js";
import { matrixAutomationRouter } from "./routes/matrix-automation.js";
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
app.use(`${env.API_PREFIX}/automation`, matrixAutomationRouter);
app.use(`${env.API_PREFIX}/platform-link`, platformLinkRouter);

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
