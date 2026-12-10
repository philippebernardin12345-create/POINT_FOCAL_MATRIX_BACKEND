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

  it("seeds N1 without consuming a slot and settles G1 only for the first placement", async function () {
    const factory = await ethers.getContractFactory("PointFocalMatrixPositionsHarness");
    const initialized = await factory.deploy();
    await initialized.initializeRoot(member);
    await expect(initialized.initializeRoot(member)).to.be.revertedWithCustomError(initialized, "RootAlreadyInitialized");
    await initialized.openInvitedEntry(ethers.id("first-invite"), 1);
    await expect(initialized.settlePlaced(1, 1, 0, 2)).to.be.revertedWithCustomError(initialized, "InvalidGainPayer");

    await initialized.placeWaiting(1, 1);
    expect(await initialized.placement(1, 1)).to.deep.equal([0n, 0n, 0n]);
    expect(await initialized.placement(1, 2)).to.deep.equal([1n, 1n, 1n]);
    await expect(initialized.settlePlaced(1, 1, 0, 1)).to.be.revertedWithCustomError(initialized, "InvalidGainPayer");
    await initialized.settlePlaced(1, 1, 0, 2);
    await expect(initialized.settlePlaced(1, 1, 0, 2)).to.be.revertedWithCustomError(initialized, "GainAlreadySettled");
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

  it("queues purchases and upgrades in their own level and drains only the available batch", async function () {
    await ledger.advance(1);
    await ledger.settle(1, 2, 0);
    await ledger.advance(2);

    expect(await ledger.placeWaiting.staticCall(1, 10)).to.equal(0n);
    await ledger.openMatrix(1, 1);
    await ledger.openMatrix(2, 1);
    await ledger.placeWaiting(1, 2);
    expect(await ledger.placement(1, 2)).to.deep.equal([1n, 1n, 2n]);
    expect(await ledger.placement(1, 3)).to.deep.equal([0n, 0n, 0n]);
    await ledger.placeWaiting(1, 1);
    expect(await ledger.placement(1, 3)).to.deep.equal([1n, 2n, 1n]);
    expect(await ledger.placeWaiting.staticCall(1, 10)).to.equal(0n);

    await ledger.placeWaiting(2, 10);
    expect(await ledger.placement(2, 2)).to.deep.equal([1n, 3n, 2n]);
    await expect(ledger.openMatrix(2, 3)).to.be.revertedWithCustomError(ledger, "LevelNotReached");
  });

  it("places the seventh invite in an automatically opened descendant matrix in the same batch", async function () {
    const sponsor = ethers.id("sponsor");
    await ledger.openEntry(sponsor);
    await ledger.openMatrix(1, 1);
    await ledger.placeWaiting(1, 2);

    for (let index = 1; index <= 7; index++) {
      await ledger.openInvitedEntry(ethers.id("invite-" + index), 2);
    }
    await ledger.placeWaiting(1, 10);
    expect(await ledger.placement(1, 8)).to.deep.equal([2n, 2n, 4n]);
    expect(await ledger.placement(1, 9)).to.deep.equal([3n, 1n, 1n]);
    expect(await ledger.placeWaiting.staticCall(1, 1)).to.equal(0n);
    expect(await ledger.realSponsor(9)).to.equal(sponsor);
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

  it("closes N12 after G6 without creating a reposition", async function () {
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
    expect(await ledger.counts(member)).to.deep.equal([89n, 88n]);
    expect((await ledger.position(1)).closed).to.equal(true);
    expect(await ledger.position(89)).to.deep.equal([member, 1n, 1n, 1n, false]);
    await expect(ledger.settle(1, 12, 5)).to.be.revertedWithCustomError(ledger, "PositionClosed");
  });
});
