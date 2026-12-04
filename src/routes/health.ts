import { Router } from "express";
import { env } from "../config/env.js";

export const healthRouter = Router();

healthRouter.get("/", (_req, res) => {
  res.status(200).json({
    success: true,
    service: "point-focal-matrix-api",
    status: "healthy",
    environment: env.NODE_ENV,
    blockchain: {
      network: env.BNB_CHAIN_ID === 56 ? "BNB Smart Chain Mainnet" : env.BNB_CHAIN_ID === 97 ? "BNB Smart Chain Testnet" : "Custom EVM network",
      chainId: env.BNB_CHAIN_ID
    },
    timestamp: new Date().toISOString()
  });
});
