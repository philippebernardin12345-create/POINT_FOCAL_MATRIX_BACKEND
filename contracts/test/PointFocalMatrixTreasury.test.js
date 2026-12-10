const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixTreasury", function () {
  it("holds the gas seed and settles a funded G1 once from the position that triggered it", async function () {
    const [root, invite, secondInvite] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixTreasuryHarness");
    const treasury = await factory.deploy(ethers.id("root"));
    const amount = ethers.parseEther("0.002");
    const donation = ethers.parseEther("0.0018");
    const seed = ethers.parseEther("0.0002");
    const recipients = {
      member: root.address,
      structuralSponsor: root.address,
      fundingSponsor: ethers.ZeroAddress,
      root: root.address,
      acquiredPosition: false,
      fundingMode: 2
    };

    await expect(treasury.connect(invite).enter(ethers.id("invite"), { value: donation }))
      .to.be.revertedWithCustomError(treasury, "IncorrectEntryAmount");
    await treasury.connect(invite).enter(ethers.id("invite"), { value: amount });
    await treasury.connect(secondInvite).enter(ethers.id("second"), { value: amount });
    expect(await treasury.balances(2, root.address)).to.deep.equal([donation, seed * 2n, 0n]);

    await expect(treasury.settle(0, 3, recipients)).to.be.revertedWithCustomError(treasury, "InvalidGainPayer");
    expect(await treasury.balances(3, root.address)).to.deep.equal([donation, seed * 2n, 0n]);

    await treasury.settle(0, 2, recipients);
    expect(await treasury.balances(2, root.address)).to.deep.equal([0n, seed * 2n, donation]);
    await expect(treasury.settle(0, 2, recipients)).to.be.revertedWithCustomError(treasury, "InsufficientDonationCredit");
    await expect(treasury.withdraw()).to.changeEtherBalances([treasury, root], [-donation, donation]);
    await expect(treasury.withdraw()).to.be.revertedWithCustomError(treasury, "NothingToWithdraw");
    expect(await ethers.provider.getBalance(await treasury.getAddress())).to.equal(seed * 2n + donation);
  });
  it("automatically funds advancement from the three N1 upgrade donations", async function () {
    const [root, invite] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixTreasuryHarness");
    const treasury = await factory.deploy(ethers.id("root"));
    const recipients = {
      member: root.address,
      structuralSponsor: root.address,
      fundingSponsor: ethers.ZeroAddress,
      root: root.address,
      acquiredPosition: false,
      fundingMode: 0
    };
    for (let index = 0; index < 4; index++) {
      await treasury.connect(invite).enter(ethers.id("entry-" + index), { value: ethers.parseEther("0.002") });
    }
    await treasury.settle(1, 3, recipients);
    await treasury.settle(2, 4, recipients);
    expect(await treasury.progression()).to.deep.equal([1n, ethers.parseEther("0.0036"), 0n]);
    await treasury.settle(3, 5, recipients);
    expect(await treasury.progression()).to.deep.equal([2n, 0n, ethers.parseEther("0.0054")]);
  });
  it("uses G1 purchase proceeds to back both new positions without duplicating the root balance", async function () {
    const [root, member] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixTreasuryHarness");
    const treasury = await factory.deploy(ethers.id("root"));
    await treasury.fixtureLevelTwo(ethers.id("payer"), { value: ethers.parseEther("0.0054") });
    await treasury.settleFirstN2(2, {
      member: member.address,
      structuralSponsor: ethers.ZeroAddress,
      fundingSponsor: ethers.ZeroAddress,
      root: root.address,
      acquiredPosition: false,
      fundingMode: 0
    });

    const reserve = ethers.parseEther("0.0004");
    const donation = ethers.parseEther("0.0018");
    expect(await treasury.balances(3, root.address)).to.deep.equal([donation, reserve, 0n]);
    expect(await treasury.balances(4, member.address)).to.deep.equal([donation, reserve, ethers.parseEther("0.0014")]);
  });

  it("funds all 25 bonus positions from gas and retains each entry seed", async function () {
    const [root] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixTreasuryHarness");
    const member = ethers.id("root");
    const treasury = await factory.deploy(member);
    await treasury.fixtureLeaderLevelFive();
    await expect(treasury.claimBonus(member)).to.be.revertedWithCustomError(treasury, "InsufficientGasReserve");

    await treasury.depositGas({ value: ethers.parseEther("0.100") });
    await treasury.claimBonus(member);
    const reserve = ethers.parseEther("0.005");
    const donation = ethers.parseEther("0.0018");
    expect(await treasury.balances(2, root.address)).to.deep.equal([donation, reserve, 0n]);
    expect(await treasury.balances(26, root.address)).to.deep.equal([donation, reserve, 0n]);
    expect(await treasury.balances(27, root.address)).to.deep.equal([0n, reserve, 0n]);
    await expect(treasury.claimBonus(member)).to.be.revertedWithCustomError(treasury, "BonusUnavailable");
    expect(await treasury.gasSurplus()).to.equal(ethers.parseEther("0.050"));

    const [, recipient] = await ethers.getSigners();
    await treasury.placeN1(7);
    await treasury.settleBonusG1(2, 8, {
      member: recipient.address,
      structuralSponsor: ethers.ZeroAddress,
      fundingSponsor: ethers.ZeroAddress,
      root: root.address,
      acquiredPosition: true,
      fundingMode: 0
    });
    expect(await treasury.balances(8, root.address)).to.deep.equal([0n, reserve, donation]);
    expect(await treasury.balances(8, recipient.address)).to.deep.equal([0n, reserve, 0n]);
  });
  it("uses the N1 G6 donation to fund a reposition without taking gas from the reserve", async function () {
    const [root, payer] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixTreasuryHarness");
    const treasury = await factory.deploy(ethers.id("root"));
    const amount = ethers.parseEther("0.002");
    const donation = ethers.parseEther("0.0018");
    const reserve = ethers.parseEther("0.0012");
    const recipients = {
      member: root.address,
      structuralSponsor: ethers.ZeroAddress,
      fundingSponsor: ethers.ZeroAddress,
      root: root.address,
      acquiredPosition: false,
      fundingMode: 0
    };
    for (let index = 0; index < 6; index++) {
      await treasury.connect(payer).enter(ethers.id("reposition-payer-" + index), { value: amount });
    }

    await treasury.settle(5, 7, recipients);

    expect(await treasury.balances(7, root.address)).to.deep.equal([0n, reserve, 0n]);
    expect(await treasury.balances(8, root.address)).to.deep.equal([donation, reserve, 0n]);
    await expect(treasury.settle(5, 7, recipients))
      .to.be.revertedWithCustomError(treasury, "InsufficientDonationCredit");
  });
});
