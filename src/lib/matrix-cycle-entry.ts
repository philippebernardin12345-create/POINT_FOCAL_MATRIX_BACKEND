import { AbiCoder, getBytes, id, Interface, keccak256, Signature, Wallet } from "ethers";

export const testnetChainId = 97n;
export const entryValue = 2_000_000_000_000_000n;

export const cycleEntryAbi = [
  "function enterN1ForGain(address member, address sponsor, bytes32 memberReference, address referenceAccount, uint8 gain, (uint256 deadline, uint8 v, bytes32 r, bytes32 s) proof) payable",
  "function invitationSigner() view returns (address)",
  "function enterN1ForCycle(bytes32 memberReference, address invitedBy, address referenceAccount, (uint256 deadline, uint8 v, bytes32 r, bytes32 s) proof) payable",
  "function enterN1ByKMForCycle(address member, bytes32 memberReference, address referenceAccount, (uint256 deadline, uint8 v, bytes32 r, bytes32 s) proof) payable",
];

export type CycleEntry = {
  mode: "SELF" | "KM";
  member: string;
  sponsor: string;
  referenceAccount: string;
  memberReference: string;
  gain?: number;
};

export async function encodeCycleEntry(
  entry: CycleEntry, contractAddress: string, signer: Wallet, deadline: number,
) {
  const km = entry.mode === "KM";
  const payer = km ? entry.sponsor : entry.member;
  const coder = AbiCoder.defaultAbiCoder();
  const digest = keccak256(entry.gain === undefined ? coder.encode(
    ["bytes32", "uint256", "address", "address", "bytes32", "address", "address", "uint256"],
    [id(km ? "POINT_FOCAL_KM_CYCLE_ENTRY_V1" : "POINT_FOCAL_CYCLE_ENTRY_V1"),
      testnetChainId, contractAddress, entry.member, entry.memberReference,
      entry.sponsor, entry.referenceAccount, deadline],
  ) : coder.encode(
    ["bytes32", "uint256", "address", "address", "address", "address", "bytes32", "address", "uint8", "uint256"],
    [id("POINT_FOCAL_PAYMENT_GAIN_V1"), testnetChainId, contractAddress, payer, entry.member,
      entry.sponsor, entry.memberReference, entry.referenceAccount, entry.gain, deadline],
  ));
  const { v, r, s } = Signature.from(await signer.signMessage(getBytes(digest)));
  const proof = { deadline, v, r, s };
  const abi = new Interface(cycleEntryAbi);
  const data = entry.gain !== undefined
    ? abi.encodeFunctionData("enterN1ForGain", [
      entry.member, entry.sponsor, entry.memberReference, entry.referenceAccount, entry.gain, proof,
    ])
    : km
    ? abi.encodeFunctionData("enterN1ByKMForCycle", [entry.member, entry.memberReference, entry.referenceAccount, proof])
    : abi.encodeFunctionData("enterN1ForCycle", [entry.memberReference, entry.sponsor, entry.referenceAccount, proof]);
  return { from: payer, to: contractAddress, data, value: entryValue };
}
