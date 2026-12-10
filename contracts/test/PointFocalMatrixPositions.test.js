const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixPositions", function () {
  const member = ethers.id("member");
  let ledger;

  beforeEach(async function () {
    const factory = await ethers.getContractFactory("PointFocalMatrixPositionsHarness");
    ledger = await factory.deploy();
    await ledger.openEntry(member);
  });

  it("opens purchases on G1 once and lets those positions buy their own positions", async function () {
    await ledger.advance(1);
    await ledger.settle(1, 2, 0);
    expect(await ledger.counts(member)).to.deep.equal([3n, 3n]);
    expect(await ledger.position(2)).to.deep.equal([member, 1n, 1n, 1n, false]);

    await expect(ledger.settle(1, 2, 0)).to.be.revertedWithCustomError(ledger, "GainAlreadySettled");
    await ledger.advance(2);
    await ledger.settle(2, 2, 0);
    expect(await ledger.position(5)).to.deep.equal([member, 2n, 1n, 1n, false]);
  });

  it("counts funded leader positions once per member and level", async function () {
    await expect(ledger.fundBonus(member, 5, true)).to.be.revertedWithCustomError(ledger, "LevelNotReached");
    for (let level = 2; level <= 5; level++) await ledger.advance(1);

    await expect(ledger.fundBonus(member, 5, false)).to.be.revertedWithCustomError(ledger, "BonusUnavailable");
    await ledger.fundBonus(member, 5, true);
    expect(await ledger.counts(member)).to.deep.equal([26n, 26n]);
    expect(await ledger.position(2)).to.deep.equal([member, 0n, 1n, 3n, false]);

    for (let level = 2; level <= 5; level++) await ledger.advance(2);
    await expect(ledger.fundBonus(member, 5, true)).to.be.revertedWithCustomError(ledger, "BonusUnavailable");
  });

  it("closes N12 after G6 creates the final reposition", async function () {
    for (let level = 1; level <= 12; level++) {
      if (level > 1) await ledger.advance(1);
      for (let gain = 0; gain < 6; gain++) {
        if (level === 12 && gain === 5) break;
        await ledger.settle(1, level, gain);
      }
    }
    expect(await ledger.counts(member)).to.deep.equal([89n, 89n]);
    expect((await ledger.position(1)).closed).to.equal(false);
    await ledger.settle(1, 12, 5);
    expect(await ledger.counts(member)).to.deep.equal([90n, 89n]);
    expect((await ledger.position(1)).closed).to.equal(true);
    expect(await ledger.position(89)).to.deep.equal([member, 1n, 1n, 1n, false]);
    expect(await ledger.position(90)).to.deep.equal([member, 1n, 1n, 2n, false]);
    await expect(ledger.settle(1, 12, 5)).to.be.revertedWithCustomError(ledger, "PositionClosed");
  });
});
