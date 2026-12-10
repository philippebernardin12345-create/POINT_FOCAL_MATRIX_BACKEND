const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixRules", function () {
  let rules;

  beforeEach(async function () {
    const Factory = await ethers.getContractFactory("PointFocalMatrixRulesHarness");
    rules = await Factory.deploy();
    await rules.waitForDeployment();
  });

  it("calculates D1 progression x3 through N4 then x4 through N12", async function () {
    const expected = [
      "1800000000000000",
      "5400000000000000",
      "16200000000000000",
      "48600000000000000",
      "194400000000000000",
      "777600000000000000",
      "3110400000000000000",
      "12441600000000000000",
      "49766400000000000000",
      "199065600000000000000",
      "796262400000000000000",
      "3185049600000000000000"
    ];

    for (let level = 1; level <= 12; level++) {
      expect((await rules.levelDonation(level)).toString()).to.equal(expected[level - 1]);
    }
  });

  it("sets the initial total to 0.002 BNB", async function () {
    expect(await rules.initialEntryAmount()).to.equal(ethers.parseEther("0.002"));
  });

  it("returns the stated two-line capacities for N1, N2 and N3", async function () {
    let capacities = await rules.matrixLineCapacities(1);
    expect(capacities[0]).to.equal(2n);
    expect(capacities[1]).to.equal(4n);

    capacities = await rules.matrixLineCapacities(2);
    expect(capacities[0]).to.equal(8n);
    expect(capacities[1]).to.equal(16n);

    capacities = await rules.matrixLineCapacities(3);
    expect(capacities[0]).to.equal(32n);
    expect(capacities[1]).to.equal(64n);
  });

  it("fills both lines from left to right, starting with the top line", async function () {
    const n1Slots = [[1n, 1n], [1n, 2n], [2n, 1n], [2n, 2n], [2n, 3n], [2n, 4n]];
    for (const [occupied, slot] of n1Slots.entries()) {
      expect(await rules.nextMatrixSlot(1, occupied)).to.deep.equal(slot);
    }
    expect(await rules.nextMatrixSlot(2, 7)).to.deep.equal([3n, 8n]);
    expect(await rules.nextMatrixSlot(2, 8)).to.deep.equal([4n, 1n]);
    expect(await rules.nextMatrixSlot(2, 23)).to.deep.equal([4n, 16n]);
    expect(await rules.nextMatrixSlot(2, 0)).to.deep.equal([3n, 1n]);
    await expect(rules.nextMatrixSlot(2, 24)).to.be.revertedWithCustomError(rules, "MatrixFull");
  });

  it("routes gains at N1-N4 as G1 member, G2-G4 upgrade, G5 member, G6 root", async function () {
    for (let level = 1; level <= 4; level++) {
      expect(await rules.gainDestination(level, 0)).to.equal(0n);
      for (let position = 1; position <= 3; position++) {
        expect(await rules.gainDestination(level, position)).to.equal(1n);
      }
      expect(await rules.gainDestination(level, 4)).to.equal(0n);
      expect(await rules.gainDestination(level, 5)).to.equal(2n);
    }
  });

  it("routes gains at N5-N11 as G1 member, G2-G5 upgrade, G6 root", async function () {
    for (let level = 5; level <= 11; level++) {
      expect(await rules.gainDestination(level, 0)).to.equal(0n);
      for (let position = 1; position <= 4; position++) {
        expect(await rules.gainDestination(level, position)).to.equal(1n);
      }
      expect(await rules.gainDestination(level, 5)).to.equal(2n);
    }
  });

  it("routes all six gains to the member at N12", async function () {
    for (let position = 0; position <= 4; position++) {
      expect(await rules.gainDestination(12, position)).to.equal(0n);
    }
    expect(await rules.gainDestination(12, 5)).to.equal(0n);
  });

  it("deducts G5 at N1-N4 and G1 at N5-N12", async function () {
    for (let level = 1; level <= 4; level++) {
      expect(await rules.deductionPosition(level)).to.equal(1n);
    }
    for (let level = 5; level <= 12; level++) {
      expect(await rules.deductionPosition(level)).to.equal(0n);
    }
  });

  it("splits the deducted amount 90% / 9% / remainder to gas", async function () {
    const [member, sponsor, gas] = await rules.splitDeductedGain(10000n);
    expect(member).to.equal(9000n);
    expect(sponsor).to.equal(900n);
    expect(gas).to.equal(100n);
    expect(member + sponsor + gas).to.equal(10000n);
  });

  it("selects the one-time initial D1 refund recipient by funding mode", async function () {
    const [member, sponsor, root] = await ethers.getSigners();

    expect(await rules.initialRefundRecipient(0, member.address, sponsor.address, root.address))
      .to.equal(member.address);
    expect(await rules.initialRefundRecipient(1, member.address, sponsor.address, root.address))
      .to.equal(sponsor.address);
    expect(await rules.initialRefundRecipient(2, member.address, sponsor.address, root.address))
      .to.equal(root.address);
  });

  it("rejects invalid levels", async function () {
    await expect(rules.levelDonation(0)).to.be.revertedWithCustomError(rules, "InvalidLevel");
    await expect(rules.levelDonation(13)).to.be.revertedWithCustomError(rules, "InvalidLevel");
  });

  it("funds each automatic purchase from G1 after any G1 deduction", async function () {
    expect(await rules.automaticPurchaseSettlement(1)).to.deep.equal([0n, 0n, 0n]);
    expect(await rules.automaticPurchaseSettlement(2)).to.deep.equal([
      2n, ethers.parseEther("0.004"), ethers.parseEther("0.0014")
    ]);
    expect(await rules.automaticPurchaseSettlement(5)).to.deep.equal([
      5n, ethers.parseEther("0.010"), ethers.parseEther("0.16496")
    ]);
    const [count, rootAmount, memberAmount] = await rules.automaticPurchaseSettlement(12);
    expect(count).to.equal(12n);
    expect(rootAmount).to.equal(ethers.parseEther("0.024"));
    expect(memberAmount + rootAmount).to.equal(ethers.parseEther("2866.54464"));
  });

  it("quotes 200 gas-funded positions for a leader across N5 to N12", async function () {
    expect(await rules.leaderBonus(4, true, false)).to.deep.equal([0n, 0n]);
    expect(await rules.leaderBonus(5, false, false)).to.deep.equal([0n, 0n]);
    expect(await rules.leaderBonus(5, true, true)).to.deep.equal([0n, 0n]);
    let positions = 0n;
    let funding = 0n;
    for (let level = 5; level <= 12; level++) {
      const [count, amount] = await rules.leaderBonus(level, true, false);
      expect(amount).to.equal(ethers.parseEther("0.050"));
      positions += count;
      funding += amount;
    }
    expect(positions).to.equal(200n);
    expect(funding).to.equal(ethers.parseEther("0.4"));
  });

  it("routes the 9% share to the owner of an acquired position", async function () {
    const [member, sponsor] = await ethers.getSigners();
    expect(await rules.deductionRecipient(member.address, sponsor.address, true))
      .to.equal(member.address);
    expect(await rules.deductionRecipient(member.address, sponsor.address, false))
      .to.equal(sponsor.address);
  });
});
