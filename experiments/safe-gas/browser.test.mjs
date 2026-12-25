import test from 'node:test';
import assert from 'node:assert/strict';
import {previewDeployment} from './browser.mjs';
test('rejects missing provider', async()=>assert.rejects(previewDeployment(null),/Invalid input/));
test('rejects mainnet before requesting accounts',async()=>{
 const calls=[];
 const provider={request:async({method})=>{calls.push(method);return '0x38';}};
 await assert.rejects(previewDeployment(provider),/Select BSC Testnet/);
 assert.deepEqual(calls,['eth_chainId']);
});
test('rejects missing account on testnet',async()=>{
 const provider={request:async({method})=>method==='eth_chainId'?'0x61':[]};
 await assert.rejects(previewDeployment(provider),/Invalid owner/);
});
test('rejects invalid nonce',async()=>assert.rejects(previewDeployment({request:async()=>{throw Error('unexpected call')}},'bad'),/Invalid input/));
