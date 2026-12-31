import { Contract, getAddress, JsonRpcProvider, Wallet } from "ethers";
import { setTimeout as delay } from "node:timers/promises";

const DAY = 86_400;
const HOUR = 3_600;
const CONFIRMATIONS = 12;
const ABI = [
  "function testTreasury() view returns (address)",
  "function lastGasReportPeriod() view returns (uint256)",
  "function dailySurplusRemaining() view returns (uint256)",
  "function recordDailyGasReport(uint256 confirmedGasSpent)",
  "function distributeDailySurplus(uint8 maxEntries)",
];

function required(name) {
  const value = process.env[name];
  if (!value) throw new Error(`Missing configuration: ${name}`);
  return value;
}

async function blockAtOrAfter(provider, timestamp, low, high) {
  while (low < high) {
    const middle = Math.floor((low + high) / 2);
    const block = await provider.getBlock(middle);
    if (!block) throw new Error("RPC omitted a block during period lookup");
    if (block.timestamp < timestamp) low = middle + 1;
    else high = middle;
  }
  return low;
}

async function confirmedTreasuryGas(provider, address, treasury, firstBlock, lastBlock) {
  const seen = new Set();
  let total = 0n;
  // Restrict the calculation to successful, event-emitting Matrix transactions
  // directly paid by the test treasury. Deduplicate multi-event transactions.
  for (let fromBlock = firstBlock; fromBlock <= lastBlock; fromBlock += 1000) {
    const logs = await provider.getLogs({ address, fromBlock, toBlock: Math.min(fromBlock + 999, lastBlock) });
    for (const { transactionHash } of logs) {
      if (seen.has(transactionHash)) continue;
      seen.add(transactionHash);
      const receipt = await provider.getTransactionReceipt(transactionHash);
      if (!receipt || receipt.status !== 1 || receipt.gasPrice == null) {
        throw new Error("Unable to verify a Matrix receipt");
      }
      if (getAddress(receipt.from) === treasury && receipt.to && getAddress(receipt.to) === address) {
        total += receipt.gasUsed * receipt.gasPrice;
      }
    }
  }
  return total;
}

async function distribute(contract) {
  for (let batch = 0; batch < 200; batch++) {
    if (await contract.dailySurplusRemaining() === 0n) return;
    await (await contract.distributeDailySurplus(25)).wait(CONFIRMATIONS);
  }
  if (await contract.dailySurplusRemaining() !== 0n) throw new Error("Surplus remains pending after 200 batches");
}

async function main() {
  const provider = new JsonRpcProvider(required("BNB_RPC_URL"));
  try {
    if ((await provider.getNetwork()).chainId !== 97n) throw new Error("BSC Testnet required");
    const address = getAddress(required("MATRIX_N1_TESTNET_CONTRACT"));
    if (await provider.getCode(address) === "0x") throw new Error("No deployed Matrix contract at configured address");
    const signer = new Wallet(required("MATRIX_TEST_TREASURY_KEY"), provider);
    const contract = new Contract(address, ABI, signer);
    if (getAddress(await contract.testTreasury()) !== signer.address) throw new Error("Configured signer is not the contract test treasury");

    const now = Math.floor(Date.now() / 1000);
    const period = Math.floor((now + HOUR) / DAY);
    const boundary = period * DAY - HOUR;
    const recorded = await contract.lastGasReportPeriod();
    if (recorded > BigInt(period)) throw new Error("Contract period is ahead of runner clock");
    await distribute(contract);
    if (recorded === BigInt(period)) return;

    let confirmed;
    for (let attempt = 0; attempt < 60; attempt++) {
      const height = await provider.getBlockNumber() - CONFIRMATIONS;
      if (height > 0) {
        const block = await provider.getBlock(height);
        if (block && block.timestamp >= boundary) {
          confirmed = block;
          break;
        }
      }
      await delay(10_000);
    }
    if (!confirmed) throw new Error("No sufficiently confirmed block at the daily boundary");
    const first = await blockAtOrAfter(provider, boundary - DAY, 0, confirmed.number);
    const end = await blockAtOrAfter(provider, boundary, first, confirmed.number);
    const spent = await confirmedTreasuryGas(provider, address, signer.address, first, end - 1);
    if (Math.floor((Date.now() / 1000 + HOUR) / DAY) !== period) throw new Error("Daily period changed during calculation");
    await (await contract.recordDailyGasReport(spent)).wait(CONFIRMATIONS);
    await distribute(contract);
    console.log(`Matrix gas report completed for UTC period ${period}`);
  } finally {
    provider.destroy();
  }
}

main().catch((error) => {
  console.error("Matrix daily gas automation did not complete:", error.shortMessage ?? error.message);
  process.exitCode = 1;
});
