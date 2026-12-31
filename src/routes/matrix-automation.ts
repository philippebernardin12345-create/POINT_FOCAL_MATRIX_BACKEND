import { createClient } from "@supabase/supabase-js";
import { Contract, getAddress, Interface, JsonRpcProvider } from "ethers";
import { Router } from "express";
import { env } from "../config/env.js";

export const matrixAutomationRouter = Router();

const abi = [
  "function testTreasury() view returns (address)",
  "function gasBuffer() view returns (uint256)",
  "function gasReserve() view returns (uint256)",
  "function lastGasReportPeriod() view returns (uint256)",
  "function dailySurplusRemaining() view returns (uint256)",
  "function fundGasBuffer() payable",
];
const provider = env.BNB_RPC_URL ? new JsonRpcProvider(env.BNB_RPC_URL) : null;
const authClient = env.SUPABASE_URL && env.SUPABASE_ANON_KEY
  ? createClient(env.SUPABASE_URL, env.SUPABASE_ANON_KEY, { auth: { persistSession: false } })
  : null;

matrixAutomationRouter.get("/gas", async (req, res) => {
  res.set("Cache-Control", "no-store");
  const adminId = process.env.MATRIX_GAS_ADMIN_USER_ID;
  if (!authClient || !adminId || !provider || !env.MATRIX_N1_TESTNET_CONTRACT) {
    res.status(503).json({ error: "MATRIX_AUTOMATION_NOT_CONFIGURED" });
    return;
  }
  const token = req.headers.authorization?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) {
    res.status(401).json({ error: "MATRIX_AUTH_REQUIRED" });
    return;
  }
  const { data, error } = await authClient.auth.getUser(token);
  if (error || !data.user) {
    res.status(401).json({ error: "MATRIX_SESSION_INVALID" });
    return;
  }
  if (data.user.id !== adminId) {
    res.status(403).json({ error: "MATRIX_ADMIN_REQUIRED" });
    return;
  }

  try {
    if ((await provider.getNetwork()).chainId !== 97n) throw new Error("Expected BSC Testnet");
    const contractAddress = getAddress(env.MATRIX_N1_TESTNET_CONTRACT);
    const newest = await provider.getBlockNumber();
    const blockTag = newest - 12;
    if (blockTag < 0) throw new Error("No confirmed block");
    const contract = new Contract(contractAddress, abi, provider);
    const [treasury, balance, reserve, period, pending]: [string, bigint, bigint, bigint, bigint] =
      await Promise.all([
        contract.getFunction("testTreasury").staticCall({ blockTag }),
        contract.getFunction("gasBuffer").staticCall({ blockTag }),
        contract.getFunction("gasReserve").staticCall({ blockTag }),
        contract.getFunction("lastGasReportPeriod").staticCall({ blockTag }),
        contract.getFunction("dailySurplusRemaining").staticCall({ blockTag }),
      ]);
    const committed = reserve + pending;
    res.json({
      success: true,
      data: {
        chainId: 97,
        block: blockTag,
        balanceWei: balance.toString(),
        reserveWei: reserve.toString(),
        pendingSurplusWei: pending.toString(),
        availableWei: (balance > committed ? balance - committed : 0n).toString(),
        lastReportPeriod: period.toString(),
        funding: { from: treasury, to: contractAddress, data: new Interface(abi).encodeFunctionData("fundGasBuffer") },
      },
    });
  } catch {
    res.status(502).json({ error: "MATRIX_GAS_READ_FAILED" });
  }
});
