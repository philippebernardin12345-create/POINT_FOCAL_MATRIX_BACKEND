import { createHash, timingSafeEqual } from "node:crypto";
import { AbiCoder, Contract, getAddress, getBytes, Interface, isAddress, JsonRpcProvider, keccak256, parseEther, Signature, toUtf8Bytes, Wallet, ZeroAddress } from "ethers";
import { Router, type Request, type Response } from "express";
import { createClient } from "@supabase/supabase-js";
import { env } from "../config/env.js";

export const platformLinkRouter = Router();

const publishableKey = env.SUPABASE_PUBLISHABLE_KEY || env.SUPABASE_ANON_KEY;
const secretKey = env.SUPABASE_SECRET_KEY || env.SUPABASE_SERVICE_ROLE_KEY;

const configured = Boolean(
  env.SUPABASE_URL &&
  publishableKey &&
  secretKey &&
  env.POINT_FOCAL_API_URL
);

const authClient = configured
  ? createClient(env.SUPABASE_URL!, publishableKey!, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false }
    })
  : null;

const adminClient = configured
  ? createClient(env.SUPABASE_URL!, secretKey!, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false }
    })
  : null;

function bearerToken(req: Request): string | null {
  const value = req.headers.authorization;
  if (!value?.startsWith("Bearer ")) return null;
  return value.slice(7).trim() || null;
}

async function authenticateMatrixMember(req: Request, res: Response) {
  if (!configured || !authClient || !adminClient) {
    res.status(503).json({
      success: false,
      error: { code: "PLATFORM_LINK_NOT_CONFIGURED", message: "Account linking is not configured." }
    });
    return null;
  }

  const token = bearerToken(req);
  if (!token) {
    res.status(401).json({
      success: false,
      error: { code: "MATRIX_AUTH_REQUIRED", message: "A valid MATRIX session is required." }
    });
    return null;
  }

  const { data, error } = await authClient.auth.getUser(token);
  if (error || !data.user) {
    res.status(401).json({
      success: false,
      error: { code: "MATRIX_SESSION_INVALID", message: "The MATRIX session is invalid or expired." }
    });
    return null;
  }

  const { data: member, error: memberError } = await adminClient
    .from("member_profiles")
    .select("id, sponsor_id, account_status, member_code, wallet_address")
    .eq("id", data.user.id)
    .maybeSingle();

  if (memberError || !member) {
    res.status(403).json({
      success: false,
      error: { code: "MATRIX_MEMBER_NOT_FOUND", message: "No MATRIX member profile is linked to this session." }
    });
    return null;
  }

  // Account linking is identity verification only. MATRIX profiles may
  // legitimately remain pending before any on-chain activity; do not
  // require financial activation to associate the same sponsor genealogy.

  return member;
}

platformLinkRouter.get("/access", async (req, res) => {
  try {
    const member = await authenticateMatrixMember(req, res);
    if (!member || !adminClient) return;

    const { data: access, error } = await adminClient
      .from("member_link_access")
      .select("point_focal_app_link_active, point_focal_community_link, matrix_km_link_active, matrix_km_code, matrix_ordinary_link_active, matrix_ordinary_link_blocked, platform_link_status")
      .eq("matrix_user_id", member.id)
      .maybeSingle();

    if (error) throw error;

    res.json({
      success: true,
      data: {
        status: access?.platform_link_status ?? "matrix_only",
        pointFocalAccountLinked: access?.point_focal_app_link_active === true,
        pointFocalCommunityLinkEnabled: access?.point_focal_app_link_active === true,
        pointFocalCommunityLink: access?.point_focal_community_link ?? null,
        matrixKmLinkEnabled: access?.matrix_km_link_active === true,
        matrixKmLink: access?.matrix_km_link_active === true && access.matrix_km_code
          ? `https://matrix.pointfocalapp.com/?km=${access.matrix_km_code}`
          : null,
        ordinaryMatrixLinkEnabled: access?.matrix_ordinary_link_active === true,
        ordinaryMatrixLinkBlocked: access?.matrix_ordinary_link_blocked === true
      }
    });
  } catch (error) {
    console.error("[PlatformLink] Access check failed:", error);
    res.status(500).json({
      success: false,
      error: { code: "PLATFORM_LINK_ACCESS_FAILED", message: "Unable to check platform-link access." }
    });
  }
});

platformLinkRouter.post("/verify", async (req, res) => {
  try {
    const member = await authenticateMatrixMember(req, res);
    if (!member || !adminClient) return;

    const pointFocalAccessToken =
      typeof req.body?.pointFocalAccessToken === "string"
        ? req.body.pointFocalAccessToken.trim()
        : "";

    if (!pointFocalAccessToken || pointFocalAccessToken.length > 8192) {
      res.status(400).json({
        success: false,
        error: { code: "POINT_FOCAL_SESSION_REQUIRED", message: "A valid POINT FOCAL session is required." }
      });
      return;
    }

    // POINT FOCAL APP verifies its own JWT and returns the authenticated user's
    // database identity and immutable sponsor. Never trust browser-supplied IDs.
    const appResponse = await fetch(`${env.POINT_FOCAL_API_URL}/auth/platform-identity`, {
      method: "GET",
      headers: { Authorization: `Bearer ${pointFocalAccessToken}`, Accept: "application/json" },
      signal: AbortSignal.timeout(10000)
    });

    if (!appResponse.ok) {
      res.status(401).json({
        success: false,
        error: { code: "POINT_FOCAL_SESSION_INVALID", message: "The POINT FOCAL APP session could not be verified." }
      });
      return;
    }

    const appPayload: any = await appResponse.json();
    const appUser = appPayload?.data;
    if (appPayload?.success !== true || !appUser?.id ||
        !(appUser.sponsorId === null || typeof appUser.sponsorId === "string") ||
        !["pending", "active"].includes(appUser.status) || appUser.emailConfirmed !== true) {
      res.status(403).json({
        success: false,
        error: { code: "POINT_FOCAL_ACCOUNT_NOT_ELIGIBLE", message: "The POINT FOCAL APP account must be pending or active and its email confirmed." }
      });
      return;
    }

    const communityLink = appUser.communityLink ?? null;
    if (communityLink !== null &&
        (typeof communityLink !== "string" ||
         !/^https:\/\/pointfocalapp\.com\/register\.html\?ref=[A-Z]{4}[0-9]{4}$/.test(communityLink))) {
      res.status(502).json({
        success: false,
        error: { code: "POINT_FOCAL_LINK_INVALID", message: "POINT FOCAL APP returned an invalid personal community link." }
      });
      return;
    }

    const { data: existing, error: existingError } = await adminClient
      .from("platform_account_links")
      .select("matrix_user_id, point_focal_user_id, link_status, point_focal_community_link")
      .eq("matrix_user_id", member.id)
      .maybeSingle();

    if (existingError) throw existingError;

    if (existing?.link_status === "suspended") {
      res.status(409).json({
        success: false,
        error: { code: "PLATFORM_LINK_SUSPENDED", message: "This association is suspended and requires administrative review." }
      });
      return;
    }

    if (existing && existing.link_status !== "pending" && existing.point_focal_user_id !== appUser.id) {
      res.status(409).json({
        success: false,
        error: { code: "MATRIX_ACCOUNT_ALREADY_LINKED", message: "This MATRIX account is already associated with another POINT FOCAL account." }
      });
      return;
    }

    if (existing?.link_status === "verified") {
      const { error: linkRefreshError } = await adminClient
        .from("platform_account_links")
        .update({ point_focal_community_link: communityLink })
        .eq("matrix_user_id", member.id)
        .eq("link_status", "verified");
      if (linkRefreshError) throw linkRefreshError;
      res.json({
        success: true,
        data: {
          status: "verified",
          alreadyVerified: true,
          pointFocalCommunityLink: communityLink
        }
      });
      return;
    }

    if (!existing) {
      const { error: insertError } = await adminClient
        .from("platform_account_links")
        .insert({
          matrix_user_id: member.id,
          point_focal_user_id: appUser.id,
          point_focal_sponsor_user_id: appUser.sponsorId,
          point_focal_community_link: communityLink,
          link_status: "pending"
        });
      if (insertError) {
        if (insertError.code === "23505") {
          res.status(409).json({
            success: false,
            error: { code: "POINT_FOCAL_ACCOUNT_ALREADY_LINKED", message: "This POINT FOCAL account is already associated with another MATRIX account." }
          });
          return;
        }
        throw insertError;
      }
    } else {
      // A pending association is not yet an immutable identity mapping.
      // Allow the member to correct the APP account before verification.
      // Verified and suspended mappings remain protected by both this route
      // and the database trigger.
      const { error: refreshError } = await adminClient
        .from("platform_account_links")
        .update({
          point_focal_user_id: appUser.id,
          point_focal_sponsor_user_id: appUser.sponsorId,
          point_focal_community_link: communityLink
        })
        .eq("matrix_user_id", member.id)
        .eq("link_status", "pending");
      if (refreshError) {
        if (refreshError.code === "23505") {
          res.status(409).json({
            success: false,
            error: { code: "POINT_FOCAL_ACCOUNT_ALREADY_LINKED", message: "This POINT FOCAL account is already associated with another MATRIX account." }
          });
          return;
        }
        throw refreshError;
      }
    }

    // The database trigger independently checks that both accounts have the
    // same sponsor mapping before allowing the transition to verified.
    const { error: verifyError } = await adminClient
      .from("platform_account_links")
      .update({ link_status: "verified", verified_at: new Date().toISOString() })
      .eq("matrix_user_id", member.id)
      .eq("link_status", "pending");

    if (verifyError) {
      res.status(409).json({
        success: false,
        error: {
          code: "SPONSOR_MISMATCH_OR_VERIFICATION_FAILED",
          message: "The two accounts could not be linked. Their sponsor genealogy must match exactly."
        }
      });
      return;
    }

    res.json({
      success: true,
      data: {
        status: "verified",
        pointFocalCommunityLinkEnabled: communityLink !== null,
        pointFocalCommunityLink: communityLink,
        matrixKmLinkEnabled: true,
        ordinaryMatrixLinkEnabled: communityLink === null
      }
    });
  } catch (error) {
    console.error("[PlatformLink] Verification failed:", error);
    res.status(500).json({
      success: false,
      error: { code: "PLATFORM_LINK_VERIFICATION_FAILED", message: "Unable to verify the platform association." }
    });
  }
});

platformLinkRouter.post("/prepare-app-link", async (req, res) => {
  const secret = env.POINT_FOCAL_LINK_HANDOFF_SECRET;
  if (!secret || !adminClient) {
    res.status(503).json({ success: false, code: "HANDOFF_NOT_CONFIGURED" });
    return;
  }

  const hash = (value: string) => createHash("sha256").update(value).digest();
  const provided = bearerToken(req);
  if (!provided || !timingSafeEqual(hash(provided), hash(secret))) {
    res.status(401).json({ success: false, code: "HANDOFF_UNAUTHORIZED" });
    return;
  }

  const pointFocalUserId = typeof req.body?.pointFocalUserId === "string"
    ? req.body.pointFocalUserId : "";
  if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(pointFocalUserId)) {
    res.status(400).json({ success: false, code: "INVALID_APP_ACCOUNT" });
    return;
  }

  try {
    const { data, error } = await adminClient
      .from("platform_account_links")
      .update({ matrix_ordinary_link_revoked: true })
      .eq("point_focal_user_id", pointFocalUserId)
      .eq("link_status", "verified")
      .select("matrix_ordinary_link_revoked")
      .maybeSingle();

    if (error) throw error;
    if (!data?.matrix_ordinary_link_revoked) {
      res.status(409).json({ success: false, code: "VERIFIED_MATRIX_ASSOCIATION_REQUIRED" });
      return;
    }

    res.json({ success: true, ordinaryMatrixLinkRevoked: true });
  } catch (error) {
    console.error("[PlatformLink] App link handoff failed:", error);
    res.status(500).json({ success: false, code: "HANDOFF_FAILED" });
  }
});

platformLinkRouter.post("/n1-invitation-proof", async (req, res) => {
  res.set("Cache-Control", "no-store");
  const contract = env.MATRIX_N1_TESTNET_CONTRACT;
  const privateKey = env.MATRIX_N1_TESTNET_SIGNER_KEY;
  if (env.BNB_CHAIN_ID !== 97 || !contract || !privateKey || contract === ZeroAddress) {
    res.status(503).json({ success: false, code: "N1_TESTNET_SIGNING_UNAVAILABLE" });
    return;
  }

  try {
    const member = await authenticateMatrixMember(req, res);
    if (!member || !adminClient) return;

    const { data: invitation, error } = await adminClient
      .from("matrix_signup_invitations")
      .select("sponsor_id, wallet_address")
      .eq("member_id", member.id)
      .maybeSingle();
    if (error) throw error;
    if (!invitation || invitation.sponsor_id !== member.sponsor_id ||
        !["pending", "active"].includes(member.account_status)) {
      res.status(403).json({ success: false, code: "MATRIX_VERIFIED_INVITATION_REQUIRED" });
      return;
    }

    const { data: sponsor, error: sponsorError } = await adminClient
      .from("member_profiles")
      .select("wallet_address")
      .eq("id", invitation.sponsor_id)
      .maybeSingle();
    if (sponsorError) throw sponsorError;

    const wallet = String(invitation.wallet_address || "").toLowerCase();
    const invitedBy = String(sponsor?.wallet_address || "").toLowerCase();
    const validWallet = (value: string) => /^0x[0-9a-f]{40}$/.test(value) && value !== ZeroAddress;
    if (!validWallet(wallet) || !validWallet(invitedBy) || wallet === invitedBy) {
      res.status(409).json({ success: false, code: "MATRIX_INVITATION_WALLET_INVALID" });
      return;
    }

    const deadline = Math.floor(Date.now() / 1000) + 300;
    const memberReference = "0x" + createHash("sha256").update("matrix-n1:" + member.id).digest("hex");
    const payload = keccak256(AbiCoder.defaultAbiCoder().encode(
      ["uint256", "address", "address", "bytes32", "address", "uint256"],
      [97, contract.toLowerCase(), wallet, memberReference, invitedBy, deadline]
    ));
    const signature = Signature.from(await new Wallet(privateKey).signMessage(getBytes(payload)));

    res.json({
      success: true,
      data: {
        chainId: 97, contract, wallet, memberReference, invitedBy,
        proof: { deadline, v: signature.v, r: signature.r, s: signature.s }
      }
    });
  } catch {
    console.error("[Matrix N1] Unable to issue invitation proof.");
    res.status(500).json({ success: false, code: "MATRIX_N1_PROOF_FAILED" });
  }
});

platformLinkRouter.get("/matrix-progress", async (req, res) => {
  res.set("Cache-Control", "no-store");
  try {
    const member = await authenticateMatrixMember(req, res);
    if (!member || !adminClient) return;

    const { count, error } = await adminClient
      .from("member_profiles")
      .select("id", { count: "exact", head: true });
    if (error) throw error;

    res.json({
      success: true,
      data: {
        wallet: member.wallet_address ?? null,
        registeredAccounts: count !== null && count >= 500 ? count : null
      }
    });
  } catch {
    console.error("[Matrix] Unable to load dashboard progress.");
    res.status(500).json({ success: false, code: "MATRIX_PROGRESS_FAILED" });
  }
});

const kmAuthorization = keccak256(toUtf8Bytes("POINT_FOCAL_KM_ENTRY_V1"));
const kmEvents = new Interface(["event KMEntryPaid(address indexed km, address indexed member, bytes32 indexed memberReference)"]);
const kmProvider = env.BNB_CHAIN_ID === 97 && env.BNB_RPC_URL ? new JsonRpcProvider(env.BNB_RPC_URL) : null;

platformLinkRouter.post("/km/queue", async (req, res) => {
  const member = await authenticateMatrixMember(req, res);
  if (!member || !adminClient) return;
  if (env.BNB_CHAIN_ID !== 97 || !member.sponsor_id || member.account_status !== "pending") {
    res.status(409).json({ error: "KM_MEMBER_NOT_ELIGIBLE" });
    return;
  }
  const [access, sponsor] = await Promise.all([
    adminClient.from("member_link_access").select("matrix_km_link_active")
      .eq("matrix_user_id", member.sponsor_id).maybeSingle(),
    adminClient.from("member_profiles").select("wallet_address, account_status")
      .eq("id", member.sponsor_id).maybeSingle(),
  ]);
  if (access.error || sponsor.error) throw new Error("Unable to check KM eligibility");
  if (!access.data?.matrix_km_link_active || sponsor.data?.account_status !== "active" ||
      !isAddress(member.wallet_address) || !isAddress(sponsor.data.wallet_address)) {
    res.status(403).json({ error: "KM_SPONSOR_NOT_ELIGIBLE" });
    return;
  }
  const memberReference = "0x" + createHash("sha256").update("matrix-n1:" + member.id).digest("hex");
  const { error } = await adminClient.from("matrix_km_payments").upsert({
    member_id: member.id,
    km_id: member.sponsor_id,
    member_wallet: member.wallet_address.toLowerCase(),
    km_wallet: sponsor.data.wallet_address.toLowerCase(),
    member_reference: memberReference,
  }, { onConflict: "member_id", ignoreDuplicates: true });
  if (error) throw error;
  res.status(202).json({ success: true });
});

platformLinkRouter.get("/km/next", async (req, res) => {
  res.set("Cache-Control", "no-store");
  const member = await authenticateMatrixMember(req, res);
  if (!member || !adminClient) return;
  const contractAddress = env.MATRIX_N1_TESTNET_CONTRACT;
  const signingKey = env.MATRIX_N1_TESTNET_SIGNER_KEY;
  if (!kmProvider || !contractAddress || !signingKey) {
    res.status(503).json({ error: "KM_TESTNET_NOT_CONFIGURED" });
    return;
  }
  const { data: next, error } = await adminClient.from("matrix_km_payments")
    .select("id, member_wallet, km_wallet, member_reference")
    .eq("km_id", member.id).is("confirmed_tx", null).order("id").limit(1).maybeSingle();
  if (error) throw error;
  if (!next) {
    res.json({ success: true, data: null });
    return;
  }
  const signer = new Wallet(signingKey);
  const contract = new Contract(contractAddress, ["function invitationSigner() view returns (address)"], kmProvider);
  if ((await kmProvider.getNetwork()).chainId !== 97n ||
      getAddress(await contract.getFunction("invitationSigner").staticCall()) !== signer.address) {
    throw new Error("Invalid KM Testnet signer configuration");
  }
  const deadline = Math.floor(Date.now() / 1000) + 600;
  const payload = keccak256(AbiCoder.defaultAbiCoder().encode(
    ["bytes32", "uint256", "address", "address", "bytes32", "address", "uint256"],
    [kmAuthorization, 97, contractAddress, next.member_wallet, next.member_reference, next.km_wallet, deadline],
  ));
  const proof = Signature.from(await signer.signMessage(getBytes(payload)));
  const call = new Interface(["function enterN1ByKM(address,bytes32,(uint256,uint8,bytes32,bytes32)) payable"]);
  res.json({
    success: true,
    data: {
      id: next.id,
      address: next.member_wallet,
      chainId: 97,
      payment: {
        from: next.km_wallet,
        to: contractAddress,
        value: "0x" + parseEther("0.002").toString(16),
        data: call.encodeFunctionData("enterN1ByKM", [
          next.member_wallet, next.member_reference, [deadline, proof.v, proof.r, proof.s],
        ]),
      },
    },
  });
});

platformLinkRouter.post("/km/confirm", async (req, res) => {
  const member = await authenticateMatrixMember(req, res);
  if (!member || !adminClient) return;
  if (!kmProvider || !env.MATRIX_N1_TESTNET_CONTRACT) {
    res.status(503).json({ error: "KM_TESTNET_NOT_CONFIGURED" });
    return;
  }
  const id = req.body?.id;
  const hash = req.body?.transactionHash;
  if (!Number.isSafeInteger(id) || id < 1 || typeof hash !== "string" || !/^0x[0-9a-fA-F]{64}$/.test(hash)) {
    res.status(400).json({ error: "KM_TRANSACTION_INVALID" });
    return;
  }
  const { data: item, error } = await adminClient.from("matrix_km_payments")
    .select("member_wallet, km_wallet, member_reference")
    .eq("km_id", member.id).eq("id", id).maybeSingle();
  if (error) throw error;
  if (!item) {
    res.status(404).json({ error: "KM_PAYMENT_NOT_FOUND" });
    return;
  }
  if ((await kmProvider.getNetwork()).chainId !== 97n) throw new Error("Expected BSC Testnet");
  const receipt = await kmProvider.getTransactionReceipt(hash);
  if (!receipt || await receipt.confirmations() < 12) {
    res.status(202).json({ success: false, pending: true });
    return;
  }
  const expectedContract = getAddress(env.MATRIX_N1_TESTNET_CONTRACT);
  const confirmed = receipt.status === 1 && receipt.to && getAddress(receipt.to) === expectedContract &&
    receipt.from.toLowerCase() === item.km_wallet && receipt.logs.some((log) => {
      if (getAddress(log.address) !== expectedContract) return false;
      const event = kmEvents.parseLog(log);
      return event?.name === "KMEntryPaid" && event.args.km.toLowerCase() === item.km_wallet &&
        event.args.member.toLowerCase() === item.member_wallet && event.args.memberReference === item.member_reference;
    });
  if (!confirmed) {
    res.status(409).json({ error: "KM_RECEIPT_DOES_NOT_MATCH" });
    return;
  }
  const { data: accepted, error: writeError } = await adminClient.rpc("matrix_confirm_km_payment", {
    p_km: member.id, p_payment: id, p_tx: hash.toLowerCase(),
  });
  if (writeError) throw writeError;
  res.status(accepted ? 200 : 409).json({ success: accepted === true });
});

platformLinkRouter.get("/payment-notifications", async (req, res) => {
  res.set("Cache-Control", "no-store");
  const member = await authenticateMatrixMember(req, res);
  if (!member || !adminClient) return;
  const [notifications, access] = await Promise.all([
    adminClient.from("matrix_payment_notifications").select("id, kind, transaction_hash, created_at")
      .eq("member_id", member.id).order("id", { ascending: false }).limit(25),
    adminClient.from("member_link_access").select("point_focal_app_link_active")
      .eq("matrix_user_id", member.id).maybeSingle(),
  ]);
  if (notifications.error || access.error) throw new Error("Unable to check payment notifications");
  res.json({
    success: true,
    data: notifications.data.map((item) => ({
      ...item,
      joinPointFocal: (item.kind === "km_member" || item.kind === "surplus_member") && access.data?.point_focal_app_link_active !== true,
    })),
  });
});
