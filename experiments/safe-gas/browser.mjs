import Safe from '@safe-global/protocol-kit';
import { createPublicClient, http, isAddress, zeroAddress } from 'viem';
import { bscTestnet } from 'viem/chains';

// Accept an already connected EIP-1193 provider (SafePal or WalletConnect).
// Preview only: this adapter deliberately never requests a signature or broadcasts.
export async function previewDeployment(provider, saltNonce = '20261225') {
  if (!provider?.request || !/^\d+$/.test(saltNonce)) throw Error('Invalid input');
  if (BigInt(await provider.request({method:'eth_chainId'})) !== 97n) throw Error('Select BSC Testnet (97)');
  const [owner] = await provider.request({method:'eth_requestAccounts'});
  if (!owner || !isAddress(owner) || owner.toLowerCase() === zeroAddress) throw Error('Invalid owner');
  const rpc = bscTestnet.rpcUrls.default.http[0];
  const client = createPublicClient({chain:bscTestnet,transport:http(rpc)});
  if (await client.getChainId() !== 97) throw Error('Wrong RPC network');
  const kit = await Safe.init({provider:rpc,signer:owner,predictedSafe:{
    safeAccountConfig:{owners:[owner],threshold:1},
    safeDeploymentConfig:{safeVersion:'1.4.1',saltNonce}
  }});
  if (await kit.isSafeDeployed()) throw Error('Safe already deployed');
  const tx = await kit.createSafeDeploymentTransaction();
  if (BigInt(tx.value) !== 0n || !(await client.getBytecode({address:tx.to}))) throw Error('Invalid deployment');
  const gas = await client.estimateGas({account:owner,to:tx.to,data:tx.data,value:0n});
  const gasPrice = await client.getGasPrice();
  if (BigInt(await provider.request({method:'eth_chainId'})) !== 97n) throw Error('Network changed');
  return {chainId:97,owner,predictedAddress:await kit.getAddress(),transaction:{from:owner,to:tx.to,data:tx.data,value:'0x0'},estimatedGas:gas.toString(),estimatedFeeWei:(gas*gasPrice).toString()};
}
