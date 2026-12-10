const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("PointFocalMatrixPlacement", function () {
  let placement;

  beforeEach(async function () {
    const factory = await ethers.getContractFactory("PointFocalMatrixPlacementHarness");
    placement = await factory.deploy();
  });

  it("fills the oldest matrix before moving to the next, by opening order", async function () {
    await placement.registerMatrix(1, 900);
    await placement.registerMatrix(1, 200);

    const slots = [[1n, 1n], [1n, 2n], [2n, 1n], [2n, 2n], [2n, 3n], [2n, 4n]];
    for (const [index, slot] of slots.entries()) {
      const positionId = index + 1;
      await placement.place(1, positionId);
      expect(await placement.placement(1, positionId)).to.deep.equal([900n, ...slot]);
    }

    await placement.place(1, 7);
    expect(await placement.placement(1, 7)).to.deep.equal([200n, 1n, 1n]);
  });

  it("triggers G1 through G6 on the first six arrivals, even at a level with more slots", async function () {
    await placement.registerMatrix(2, 900);
    for (let index = 0; index < 6; index++) {
      const positionId = index + 1;
      await expect(placement.place(2, positionId))
        .to.emit(placement, "GainTriggered").withArgs(2, 900, positionId, index);
    }
    await expect(placement.place(2, 7)).not.to.emit(placement, "GainTriggered");
    expect(await placement.placement(2, 7)).to.deep.equal([900n, 3n, 7n]);
  });

  it("separates levels and prevents duplicate registrations and placements", async function () {
    await expect(placement.place(1, 1)).to.be.revertedWithCustomError(placement, "NoAvailableMatrix").withArgs(1);
    await placement.registerMatrix(1, 10);
    await placement.registerMatrix(2, 20);
    await expect(placement.registerMatrix(1, 10)).to.be.revertedWithCustomError(placement, "MatrixAlreadyRegistered");

    await placement.place(1, 1);
    await expect(placement.place(1, 1)).to.be.revertedWithCustomError(placement, "PositionAlreadyPlaced");
    await placement.place(2, 1);
    expect(await placement.placement(2, 1)).to.deep.equal([20n, 3n, 1n]);
    await placement.place(1, 2);
    expect(await placement.placement(1, 2)).to.deep.equal([10n, 1n, 2n]);
  });
});
