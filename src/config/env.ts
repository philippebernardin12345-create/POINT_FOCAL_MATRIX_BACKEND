import "dotenv/config";
import { z } from "zod";

const envSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  PORT: z.coerce.number().int().positive().default(4000),
  API_PREFIX: z.string().default("/api"),
  FRONTEND_ORIGIN: z.string().url().default("http://localhost:5173"),
  BNB_CHAIN_ID: z.coerce.number().int().default(56),
  BNB_RPC_URL: z.string().url().optional().or(z.literal("")),
  SUPABASE_URL: z.string().url().optional().or(z.literal("")),
  SUPABASE_PUBLISHABLE_KEY: z.string().min(1).optional().or(z.literal("")),
  SUPABASE_SECRET_KEY: z.string().min(1).optional().or(z.literal("")),
  SUPABASE_ANON_KEY: z.string().min(1).optional().or(z.literal("")),
  SUPABASE_SERVICE_ROLE_KEY: z.string().min(1).optional().or(z.literal("")),
  MATRIX_N1_TESTNET_CONTRACT: z.string().regex(/^0x[0-9a-fA-F]{40}$/).optional(),
  MATRIX_N1_TESTNET_SIGNER_KEY: z.string().regex(/^0x[0-9a-fA-F]{64}$/).optional(),
  POINT_FOCAL_LINK_HANDOFF_SECRET: z.string().min(32).optional(),
  POINT_FOCAL_API_URL: z.string().url().default("https://point-focal.onrender.com/api")
});

const parsed = envSchema.safeParse(process.env);

if (!parsed.success) {
  console.error("Invalid environment configuration:", parsed.error.flatten().fieldErrors);
  process.exit(1);
}

export const env = parsed.data;
