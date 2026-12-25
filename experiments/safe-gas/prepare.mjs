// Experimental: no private key, no broadcast, no production integration.
import Safe from '@safe-global/protocol-kit';
import { createPublicClient, http, isAddress, zeroAddress } from 'viem';
import { bscTestnet } from 'viem/chains';

const [owner, saltNonce = '20261225'] = process.argv.slice(2);
if (!owner || !isAddress(owner) || owner.toLowerCase() === zeroAddress || !/^\d+$/.test(saltNonce)) {
  throw new Error('Usage: node prepare.mjs <test owner address> [salt nonce]');
}
const rpc = bscTestnet.rpcUrls.default.http[0];
const client = createPublicClient({ chain: bscTestnet, transport: http(rpc) });
if (await client.getChainId() !== 97) throw new Error('Testnet only');
const kit = await Safe.init({
  provider: rpc,
  signer: owner,
  predictedSafe: {
    safeAccountConfig: { owners: [owner], threshold: 1 },
    safeDeploymentConfig: { safeVersion: '1.4.1', saltNonce }
  }
});
const address = await kit.getAddress();
if (await kit.isSafeDeployed()) throw new Error('Safe already deployed; choose another nonce');
const tx = await kit.createSafeDeploymentTransaction();
if (BigInt(tx.value) !== 0n) throw new Error('Unexpected nonzero value');
if (!(await client.getBytecode({address: tx.to}))) throw new Error('Factory missing');
const gas = await client.estimateGas({ account: owner, to: tx.to, data: tx.data, value: 0n });
console.log(JSON.stringify({ chainId: 97, owner, predictedAddress: address, to: tx.to, data: tx.data, value: '0', estimatedGas: gas.toString() }, null, 2));
// Output is for review only. Never send on mainnet. No module is enabled.
