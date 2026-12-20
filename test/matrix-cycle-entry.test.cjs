const { test } = require("node:test");
const assert = require("node:assert/strict");
const { AbiCoder, getBytes, id, Interface, keccak256, verifyMessage, Wallet } = require("ethers");
const { cycleEntryAbi, encodeCycleEntry } = require("../dist/lib/matrix-cycle-entry.js");

for (const mode of ["SELF", "KM"]) {
  test(`encodes the ${mode} transaction with a signature bound to the cycle and payer`, async () => {
    const signer = Wallet.createRandom();
    const entry = {
      mode, member: Wallet.createRandom().address, sponsor: Wallet.createRandom().address,
      referenceAccount: Wallet.createRandom().address, memberReference: id("entry-reference"),
    };
    const contract = Wallet.createRandom().address;
    const deadline = 1880000000;
    const transaction = await encodeCycleEntry(entry, contract, signer, deadline);
    const decoded = new Interface(cycleEntryAbi).parseTransaction(transaction);
    const km = mode === "KM";
    assert.equal(transaction.from, km ? entry.sponsor : entry.member);
    assert.equal(transaction.to, contract);
    assert.equal(transaction.value, 2_000_000_000_000_000n);
    assert.equal(decoded.name, km ? "enterN1ByKMForCycle" : "enterN1ForCycle");
    assert.equal(decoded.args.referenceAccount, entry.referenceAccount);
    assert.equal(decoded.args.memberReference, entry.memberReference);
    if (km) assert.equal(decoded.args.member, entry.member);
    else assert.equal(decoded.args.invitedBy, entry.sponsor);

    const types = ["bytes32", "uint256", "address", "address", "bytes32", "address", "address", "uint256"];
    const fields = [
      id(km ? "POINT_FOCAL_KM_CYCLE_ENTRY_V1" : "POINT_FOCAL_CYCLE_ENTRY_V1"),
      97n, contract, entry.member, entry.memberReference, entry.sponsor, entry.referenceAccount, deadline,
    ];
    const digest = keccak256(AbiCoder.defaultAbiCoder().encode(types, fields));
    assert.equal(verifyMessage(getBytes(digest), decoded.args.proof.toObject()), signer.address);
    fields[6] = Wallet.createRandom().address;
    const differentCycle = keccak256(AbiCoder.defaultAbiCoder().encode(types, fields));
    assert.notEqual(verifyMessage(getBytes(differentCycle), decoded.args.proof.toObject()), signer.address);
  });
}

test("the API route is mounted and unavailable without explicit configuration", async () => {
  delete process.env.MATRIX_INVITATION_SIGNER_KEY;
  const { app } = require("../dist/app.js");
  const server = app.listen(0, "127.0.0.1");
  try {
    await new Promise(resolve => server.once("listening", resolve));
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/matrix/entry/prepare`, {
      method: "POST", headers: { "Content-Type": "application/json" }, body: "{}",
    });
    assert.equal(response.status, 503);
    assert.deepEqual(await response.json(), { error: "MATRIX_ENTRY_NOT_CONFIGURED" });
  } finally {
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
  }
});
