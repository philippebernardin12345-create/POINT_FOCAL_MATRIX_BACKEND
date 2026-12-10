const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixSettlement", function () {
  let settlement;
  let recipients;

  beforeEach(async function () {
    const factory = await ethers.getContractFactory("PointFocalMatrixSettlementHarness");
    settlement = await factory.deploy();
    const [member, sponsor, funder, root] = await ethers.getSigners();
    recipients = {
      member: member.address,
      structuralSponsor: sponsor.address,
      fundingSponsor: funder.address,
      root: root.address,
      acquiredPosition: true,
      fundingMode: 2
    };
  });

  it("refunds only the N1 donation, leaving the entry gas seed outside the refund", async function () {
    for (const [fundingMode, recipient] of [
      [0, recipients.member], [1, recipients.fundingSponsor], [2, recipients.root]
    ]) {
      const gain = await settlement.quote(1, 0, { ...recipients, fundingMode });
      expect(gain.refundRecipient).to.equal(recipient);
      expect(gain.refundAmount).to.equal(ethers.parseEther("0.0018"));
      expect(gain.gasAmount).to.equal(0n);
      expect(gain.positionsPurchased).to.equal(0n);
    }
  });

  it("splits N1 G5 and N5 G1, then buys N5 positions from the balance", async function () {
    const g5 = await settlement.quote(1, 4, recipients);
    expect(g5.deductionRecipient).to.equal(recipients.member);
    expect(g5.deductionAmount).to.equal(ethers.parseEther("0.000162"));
    expect(g5.gasAmount).to.equal(ethers.parseEther("0.000018"));
    const g1 = await settlement.quote(5, 0, { ...recipients, acquiredPosition: false });
    expect(g1.deductionRecipient).to.equal(recipients.structuralSponsor);
    expect(g1.memberAmount).to.equal(ethers.parseEther("0.16496"));
    expect(g1.rootAmount).to.equal(ethers.parseEther("0.010"));
    expect(g1.positionsPurchased).to.equal(5n);
  });

  it("conserves every donation and closes the N12 distribution without upgrade or reposition", async function () {
    let gross = ethers.parseEther("0.0018");
    for (let level = 1; level <= 12; level++) {
      if (level > 1) gross *= level <= 4 ? 3n : 4n;
      for (let position = 0; position < 6; position++) {
        const gain = await settlement.quote(level, position, recipients);
        expect(gain.memberAmount + gain.upgradeAmount + gain.rootAmount + gain.gasAmount
          + gain.deductionAmount + gain.refundAmount).to.equal(gross);
        expect(gain.repositions).to.equal(position === 5 && level < 12);
        if (level === 12) expect(gain.upgradeAmount).to.equal(0n);
      }
    }
    const g1 = await settlement.quote(12, 0, recipients);
    expect(g1.positionsPurchased).to.equal(12n);
    expect(g1.rootAmount).to.equal(ethers.parseEther("0.024"));
  });
});
