// Run with npm run test:integration. Set MATRIX_TEST_CONTRACT_SOURCE to the Solidity revision path.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { createServer } = require("node:http");
const { ContractFactory, id, JsonRpcProvider, parseEther } = require("ethers");
const ganache = require("ganache");
const solc = require("solc");

async function listen(server) {
  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  return `http://127.0.0.1:${server.address().port}`;
}

function close(server) {
  return new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
}

test("API prepares six real entries for one N1 cycle on a local chain", { timeout: 120000 }, async () => {
  const sourcePath = process.env.MATRIX_TEST_CONTRACT_SOURCE;
  assert.ok(sourcePath, "Set MATRIX_TEST_CONTRACT_SOURCE to the revised Matrix Solidity file");
  const filename = "Matrix.sol";
  const compiled = JSON.parse(solc.compile(JSON.stringify({
    language: "Solidity",
    sources: { [filename]: { content: readFileSync(sourcePath, "utf8") } },
    settings: { viaIR: true, optimizer: { enabled: true, runs: 200 }, evmVersion: "shanghai",
      outputSelection: { "*": { "*": ["abi", "evm.bytecode.object"] } } },
  })));
  assert.deepEqual((compiled.errors ?? []).filter(item => item.severity === "error"), []);
  const artifact = compiled.contracts[filename].PointFocalMatrixTestnet;

  const chain = ganache.server({ chain: { chainId: 97 }, logging: { quiet: true } });
  await chain.listen(0, "127.0.0.1");
  const provider = new JsonRpcProvider(`http://127.0.0.1:${chain.address().port}`);
  provider.pollingInterval = 50;
  const auth = createServer((req, res) => {
    if (req.url !== "/auth/v1/user") return res.writeHead(404).end();
    const token = req.headers.authorization;
    if (!["Bearer local-admin", "Bearer local-member"].includes(token)) return res.writeHead(401).end();
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ id: token === "Bearer local-admin" ? "local-admin" : "local-member" }));
  });
  let api;
  try {
    const [treasury, root, ...members] = await Promise.all(Array.from({ length: 8 }, (_, i) => provider.getSigner(i)));
    const rootAddress = await root.getAddress();
    const treasuryAddress = await treasury.getAddress();
    const contract = await new ContractFactory(artifact.abi, artifact.evm.bytecode.object, treasury)
      .deploy(treasuryAddress, rootAddress, treasuryAddress);
    await contract.waitForDeployment();
    const contractAddress = await contract.getAddress();
    Object.assign(process.env, {
      BNB_RPC_URL: `http://127.0.0.1:${chain.address().port}`,
      MATRIX_N1_TESTNET_CONTRACT: contractAddress,
      MATRIX_INVITATION_SIGNER_KEY: chain.provider.getInitialAccounts()[treasuryAddress.toLowerCase()].secretKey,
      MATRIX_ENTRY_ADMIN_USER_ID: "local-admin",
      SUPABASE_URL: await listen(auth),
      SUPABASE_ANON_KEY: "local-anon",
    });
    const { app } = require("../dist/app.js");
    api = createServer(app);
    const endpoint = (await listen(api)) + "/api/matrix/entry/prepare";
    function prepare(entry, token) {
      return fetch(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json", ...(token && { Authorization: `Bearer ${token}` }) },
        body: JSON.stringify(entry),
      });
    }

    const memberAddresses = await Promise.all(members.map(member => member.getAddress()));
    const sponsors = [rootAddress, rootAddress, memberAddresses[0], memberAddresses[0],
      memberAddresses[1], memberAddresses[1]];
    const firstEntry = { mode: "SELF", member: memberAddresses[0], sponsor: rootAddress,
      referenceAccount: rootAddress, memberReference: id("ROOT-G1") };
    assert.equal((await prepare(firstEntry)).status, 401);
    assert.equal((await prepare(firstEntry, "local-member")).status, 403);
    assert.equal((await prepare({ ...firstEntry, referenceAccount: memberAddresses[2] }, "local-admin")).status, 409);

    for (const [index, wallet] of members.entries()) {
      const entry = { mode: "SELF", member: memberAddresses[index], sponsor: sponsors[index],
        referenceAccount: rootAddress, memberReference: id(`ROOT-G${index + 1}`) };
      const response = await prepare(entry, "local-admin");
      const prepared = await response.json();
      assert.equal(response.status, 200, JSON.stringify(prepared));
      assert.equal(prepared.chainId, 97);
      assert.equal(BigInt(prepared.transaction.value), parseEther("0.002"));
      await (await wallet.sendTransaction({ ...prepared.transaction, gasLimit: 1500000 })).wait();
      assert.equal(await contract.fundedGainSlots(rootAddress), (1n << BigInt(index + 1)) - 1n);
    }

    assert.equal(await contract.fundedGainSlots(memberAddresses[0]), 0n);
    assert.equal(await contract.fundedGainSlots(memberAddresses[1]), 0n);
    assert.equal(await contract.upgradeReserve(rootAddress, 1), parseEther("0.0054"));
    assert.equal(await contract.withdrawable(rootAddress), parseEther("0.005346"));
    assert.equal(await contract.gasBuffer(), parseEther("0.001254"));
    const balance = BigInt(await provider.send("eth_getBalance", [contractAddress, "latest"]));
    assert.equal(balance, parseEther("0.012"));
    assert.equal(balance, await contract.upgradeReserve(rootAddress, 1)
      + await contract.withdrawable(rootAddress) + await contract.gasBuffer());
    assert.equal((await contract.laterCycles(rootAddress, 2)).level, 2n);
    assert.equal(await contract.upgradeSettled(rootAddress, 1), false);
    await assert.rejects(contract.settleLevelUpgrade.staticCall(rootAddress, 1), error => error.revert?.name === "NoPlacementAvailable");
  } finally {
    if (api) await close(api);
    if (auth.listening) await close(auth);
    provider.destroy();
    await chain.close();
  }
});
