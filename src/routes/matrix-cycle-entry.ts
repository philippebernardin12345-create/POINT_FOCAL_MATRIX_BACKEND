import { Contract, getAddress, isAddress, isError, JsonRpcProvider, Wallet, ZeroAddress } from "ethers";
import { Router } from "express";
import { z } from "zod";
import { env } from "../config/env.js";
import { cycleEntryAbi, encodeCycleEntry, testnetChainId } from "../lib/matrix-cycle-entry.js";

export const matrixCycleEntryRouter = Router();

const address = z.string().refine(isAddress).transform(getAddress).refine(value => value !== ZeroAddress);
const entrySchema = z.object({
  mode: z.enum(["SELF", "KM"]),
  member: address,
  sponsor: address,
  referenceAccount: address,
  gain: z.number().int().min(1).max(6).optional(),
  memberReference: z.string().regex(/^0x[0-9a-f]{64}$/i).refine(value => !/^0x0{64}$/i.test(value)),
}).strict().refine(entry => entry.member !== entry.sponsor);

matrixCycleEntryRouter.post("/prepare", async (req, res) => {
  res.set("Cache-Control", "no-store");
  const { SUPABASE_URL, SUPABASE_ANON_KEY, MATRIX_ENTRY_ADMIN_USER_ID,
    MATRIX_N1_TESTNET_CONTRACT, MATRIX_INVITATION_SIGNER_KEY } = process.env;
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !MATRIX_ENTRY_ADMIN_USER_ID
      || !MATRIX_N1_TESTNET_CONTRACT || !MATRIX_INVITATION_SIGNER_KEY || !env.BNB_RPC_URL) {
    res.status(503).json({ error: "MATRIX_ENTRY_NOT_CONFIGURED" });
    return;
  }

  const token = req.headers.authorization?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) {
    res.status(401).json({ error: "MATRIX_AUTH_REQUIRED" });
    return;
  }

  try {
    const auth = await fetch(new URL("/auth/v1/user", SUPABASE_URL), {
      headers: { apikey: SUPABASE_ANON_KEY, Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(10_000),
      redirect: "error",
    });
    if (auth.status === 401 || auth.status === 403) {
      res.status(401).json({ error: "MATRIX_SESSION_INVALID" });
      return;
    }
    if (!auth.ok) throw new Error("Unable to verify Matrix session");
    const user = z.object({ id: z.string().min(1) }).parse(await auth.json());
    if (user.id !== MATRIX_ENTRY_ADMIN_USER_ID) {
      res.status(403).json({ error: "MATRIX_ADMIN_REQUIRED" });
      return;
    }
  } catch {
    res.status(502).json({ error: "MATRIX_AUTH_UNAVAILABLE" });
    return;
  }

  const entry = entrySchema.safeParse(req.body);
  if (!entry.success) {
    res.status(400).json({ error: "MATRIX_ENTRY_INVALID" });
    return;
  }

  const provider = new JsonRpcProvider(env.BNB_RPC_URL);
  try {
    if ((await provider.getNetwork()).chainId !== testnetChainId) throw new Error("Expected BSC Testnet");
    const contractAddress = getAddress(MATRIX_N1_TESTNET_CONTRACT);
    const signer = new Wallet(MATRIX_INVITATION_SIGNER_KEY);
    const contract = new Contract(contractAddress, cycleEntryAbi, provider);
    const onchainSigner: string = await contract.getFunction("invitationSigner").staticCall();
    if (getAddress(onchainSigner) !== signer.address) throw new Error("Incorrect invitation signer");
    const block = await provider.getBlock("latest");
    if (!block) throw new Error("Missing chain timestamp");
    const deadline = block.timestamp + 300;
    const transaction = await encodeCycleEntry(entry.data, contractAddress, signer, deadline);

    // The contract checks the selected reference against the actual placement.
    // Check current state now and recheck at execution; FIFO can change between the two.
    await provider.call(transaction);
    res.json({ chainId: Number(testnetChainId), deadline, transaction: {
      ...transaction, value: `0x${transaction.value.toString(16)}`,
    } });
  } catch (error) {
    if (isError(error, "CALL_EXCEPTION") || isError(error, "INSUFFICIENT_FUNDS")) {
      res.status(409).json({ error: "MATRIX_ENTRY_SIMULATION_REJECTED" });
      return;
    }
    res.status(502).json({ error: "MATRIX_ENTRY_PREPARATION_FAILED" });
  } finally {
    provider.destroy();
  }
});
