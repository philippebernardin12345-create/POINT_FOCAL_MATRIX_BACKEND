import { createHash } from "node:crypto";
import { createClient } from "@supabase/supabase-js";
import { Contract, getAddress, Interface, JsonRpcProvider } from "ethers";

function required(key) {
  if (!process.env[key]) throw new Error("Missing configuration: " + key);
  return process.env[key];
}

const eventAbi = new Interface([
  "event SurplusEntryPaid(address indexed member, bytes32 indexed referenceId)",
  "event SurplusD1Credited(address indexed member, address indexed root, uint256 amount)",
]);
const messages = {
  km_member: "Ton entrée N1 de test a été financée par ton KM.",
  km_sponsor: "Ton paiement KM de test est confirmé.",
  surplus_member: "Ton entrée N1 de test a été financée par le surplus gaz.",
  surplus_root: "Un remboursement D1 financé par le surplus gaz a été crédité à la racine.",
};

function checked(result) {
  if (result.error) throw result.error;
  return result.data;
}

async function syncSurplus(db, provider, address) {
  const start = Number(required("MATRIX_TESTNET_DEPLOYMENT_BLOCK"));
  if (!Number.isSafeInteger(start) || start < 1) throw new Error("Invalid Matrix deployment block");
  if ((await provider.getNetwork()).chainId !== 97n || await provider.getCode(address) === "0x") {
    throw new Error("Expected a deployed BSC Testnet Matrix contract");
  }
  const contract = new Contract(address, ["function rootSponsor() view returns (address)"], provider);
  const root = String(await contract.rootSponsor()).toLowerCase();
  const key = address.toLowerCase();
  const cursor = checked(await db.from("matrix_automation_cursors").select("next_block")
    .eq("contract_address", key).maybeSingle());
  const last = await provider.getBlockNumber() - 12;
  let from = cursor?.next_block ?? start;
  for (let batch = 0; batch < 40 && from <= last; batch++) {
    const to = Math.min(last, from + 999);
    const logs = await provider.getLogs({
      address, fromBlock: from, toBlock: to,
      topics: [[eventAbi.getEvent("SurplusEntryPaid").topicHash, eventAbi.getEvent("SurplusD1Credited").topicHash]],
    });
    const rows = [];
    for (const log of logs) {
      const event = eventAbi.parseLog(log);
      if (!event) throw new Error("Unable to decode Matrix surplus event");
      const isRoot = event.name === "SurplusD1Credited";
      if (isRoot && event.args.root.toLowerCase() !== root) throw new Error("Unexpected root address");
      const wallet = isRoot ? root : event.args.member.toLowerCase();
      const profiles = checked(await db.from("member_profiles").select("id, sponsor_id")
        .ilike("wallet_address", wallet));
      const profile = isRoot
        ? profiles.filter((candidate) => candidate.sponsor_id == null)
        : profiles.filter((candidate) => "0x" + createHash("sha256").update("matrix-n1:" + candidate.id).digest("hex") === event.args.referenceId);
      if (profile.length !== 1) throw new Error("Confirmed Matrix event could not be mapped to a unique profile");
      rows.push({ member_id: profile[0].id, kind: isRoot ? "surplus_root" : "surplus_member", transaction_hash: log.transactionHash });
    }
    if (rows.length) checked(await db.from("matrix_payment_notifications")
      .upsert(rows, { onConflict: "member_id,kind,transaction_hash", ignoreDuplicates: true }));
    checked(await db.from("matrix_automation_cursors").upsert({ contract_address: key, next_block: to + 1 }));
    from = to + 1;
  }
}

async function sendEmails(db, key, sender) {
  const rows = checked(await db.from("matrix_payment_notifications")
    .select("id, member_id, kind").is("email_claimed_at", null).order("id").limit(100));
  for (const row of rows) {
    const { user } = checked(await db.auth.admin.getUserById(row.member_id));
    if (!user?.email || !user.email_confirmed_at) continue;
    let message = messages[row.kind];
    if (!message) throw new Error("Unknown Matrix payment notification");
    if (row.kind === "km_member" || row.kind === "surplus_member") {
      const access = checked(await db.from("member_link_access").select("point_focal_app_link_active")
        .eq("matrix_user_id", row.member_id).maybeSingle());
      if (!access?.point_focal_app_link_active) message += "\n\nJoindre gratuitement Point Focal : https://pointfocalapp.com";
    }
    const claimed = checked(await db.from("matrix_payment_notifications")
      .update({ email_claimed_at: new Date().toISOString() }).eq("id", row.id)
      .is("email_claimed_at", null).select("id").maybeSingle());
    if (!claimed) continue;
    // Ambiguous delivery is held for review instead of automatically sending twice.
    const response = await fetch("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": key, "Content-Type": "application/json" },
      body: JSON.stringify({ sender: { email: sender, name: "Point Focal Matrix" },
        to: [{ email: user.email }], subject: "Point Focal Matrix · Paiement Testnet", textContent: message }),
      signal: AbortSignal.timeout(15_000),
    });
    if (!response.ok) throw new Error("Brevo rejected notification " + row.id + " (" + response.status + ")");
    checked(await db.from("matrix_payment_notifications")
      .update({ email_sent_at: new Date().toISOString() }).eq("id", row.id));
  }
}

async function main() {
  const db = createClient(required("SUPABASE_URL"), required("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false } });
  const provider = new JsonRpcProvider(required("BNB_RPC_URL"));
  try {
    await syncSurplus(db, provider, getAddress(required("MATRIX_N1_TESTNET_CONTRACT")));
    if (process.env.MATRIX_PAYMENT_EMAILS_ENABLED === "true") {
      await sendEmails(db, required("BREVO_API_KEY"), required("MATRIX_PAYMENT_EMAIL_FROM"));
    }
  } finally {
    provider.destroy();
  }
}

main().catch((error) => {
  console.error("Matrix notification worker did not complete:", error.shortMessage ?? error.message);
  process.exitCode = 1;
});
