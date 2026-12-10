const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixN1Testnet", function () {
  it("accepts a funded N1 entry and settles its triggered donation in the same transaction", async function () {
    const [root, invite] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixN1Testnet");
    const matrix = await factory.deploy(root.address);

    await expect(matrix.connect(invite).enter(1, { value: ethers.parseEther("0.0018") }))
      .to.be.revertedWithCustomError(matrix, "IncorrectEntryAmount");
    await matrix.connect(invite).enter(1, { value: ethers.parseEther("0.002") });
    expect(await matrix.entryStatus(2)).to.deep.equal([invite.address, root.address, 1n, 1n, 1n]);
    expect(await matrix.withdrawable(root.address)).to.equal(ethers.parseEther("0.0018"));
    await expect(matrix.settleN1(2)).to.be.revertedWithCustomError(matrix, "InsufficientDonationCredit");
    await expect(matrix.withdraw()).to.changeEtherBalances(
      [matrix, root], [-ethers.parseEther("0.0018"), ethers.parseEther("0.0018")]
    );
    expect(await ethers.provider.getBalance(await matrix.getAddress())).to.equal(ethers.parseEther("0.0002"));
  });

  it("places the seventh invite in a descendant matrix after the earlier G6 reposition", async function () {
    const [root, ...invites] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("PointFocalMatrixN1Testnet");
    const matrix = await factory.deploy(root.address);

    for (const invite of invites.slice(0, 7)) {
      await matrix.connect(invite).enter(1, { value: ethers.parseEther("0.002") });
    }

    expect(await matrix.entryStatus(9)).to.deep.equal([invites[6].address, root.address, 2n, 1n, 2n]);
    expect(await matrix.withdrawable(invites[0].address)).to.equal(ethers.parseEther("0.0018"));
  });
});
