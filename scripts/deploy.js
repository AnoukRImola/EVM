const hre = require("hardhat");
const fs = require("fs");
const path = require("path");

async function main() {
  console.log("🚀 Starting deployment to Avalanche Fuji...\n");

  const [deployer] = await hre.ethers.getSigners();
  console.log("📝 Deploying with account:", deployer.address);

  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("💰 Account balance:", hre.ethers.formatEther(balance), "AVAX\n");

  // ============ 1. Deploy MockUSDT ============
  console.log("1️⃣ Deploying MockUSDT...");
  const MockUSDT = await hre.ethers.getContractFactory("MockUSDT");
  const mockUSDT = await MockUSDT.deploy();
  await mockUSDT.waitForDeployment();
  const usdtAddress = await mockUSDT.getAddress();
  console.log("✅ MockUSDT deployed at:", usdtAddress);

  // Mint some USDT to deployer for testing
  const mintAmount = hre.ethers.parseUnits("100000", 6); // 100k USDT
  await mockUSDT.mint(deployer.address, mintAmount);
  console.log("💵 Minted 100,000 USDT to deployer\n");

  // ============ 2. Deploy GaslessForwarder ============
  console.log("2️⃣ Deploying GaslessForwarder...");
  const GaslessForwarder = await hre.ethers.getContractFactory("GaslessForwarder");
  const forwarder = await GaslessForwarder.deploy();
  await forwarder.waitForDeployment();
  const forwarderAddress = await forwarder.getAddress();
  console.log("✅ GaslessForwarder deployed at:", forwarderAddress, "\n");

  // ============ 3. Deploy TrustlessWorkFactory ============
  console.log("3️⃣ Deploying TrustlessWorkFactory...");
  const TrustlessWorkFactory = await hre.ethers.getContractFactory("TrustlessWorkFactory");
  const factory = await TrustlessWorkFactory.deploy(forwarderAddress, usdtAddress);
  await factory.waitForDeployment();
  const factoryAddress = await factory.getAddress();
  console.log("✅ TrustlessWorkFactory deployed at:", factoryAddress, "\n");

  // ============ 4. Create Demo Escrows ============
  console.log("4️⃣ Creating demo escrows for presentation...\n");

  // Demo 1: Freelance Marketplace
  console.log("Creating Demo 1: Freelance Marketplace");
  const tx1 = await factory.createSingleReleaseEscrow(
    "demo-freelance-001",
    "Website Development",
    "Build a landing page for crypto startup",
    {
      approver: deployer.address,
      serviceProvider: deployer.address,
      platformAddress: deployer.address,
      releaseSigner: deployer.address,
      disputeResolver: deployer.address,
      receiver: deployer.address,
    },
    hre.ethers.parseUnits("1000", 6), // 1000 USDT
    250, // 2.5% platform fee
    ["Design wireframes", "Develop frontend", "Deploy to production"]
  );
  await tx1.wait();
  console.log("✅ Demo Freelance Escrow created\n");

  // Demo 2: DAO Bounty
  console.log("Creating Demo 2: DAO Bounty System");
  const tx2 = await factory.createSingleReleaseEscrow(
    "demo-dao-bounty-001",
    "Fix Critical Bug",
    "Resolve security vulnerability in smart contract",
    {
      approver: deployer.address,
      serviceProvider: deployer.address,
      platformAddress: deployer.address,
      releaseSigner: deployer.address,
      disputeResolver: deployer.address,
      receiver: deployer.address,
    },
    hre.ethers.parseUnits("500", 6), // 500 USDT
    100, // 1% platform fee
    ["Identify bug", "Submit fix", "Pass review"]
  );
  await tx2.wait();
  console.log("✅ Demo DAO Bounty Escrow created\n");

  // Demo 3: P2P Exchange
  console.log("Creating Demo 3: P2P Exchange");
  const tx3 = await factory.createSingleReleaseEscrow(
    "demo-p2p-001",
    "P2P USDT Trade",
    "Buy 2000 USDT with bank transfer",
    {
      approver: deployer.address,
      serviceProvider: deployer.address,
      platformAddress: deployer.address,
      releaseSigner: deployer.address,
      disputeResolver: deployer.address,
      receiver: deployer.address,
    },
    hre.ethers.parseUnits("2000", 6), // 2000 USDT
    50, // 0.5% platform fee
    ["Seller locks USDT", "Buyer sends fiat", "Seller confirms receipt"]
  );
  await tx3.wait();
  console.log("✅ Demo P2P Exchange Escrow created\n");

  // Get metrics
  const totalEscrows = await factory.getTotalEscrows();
  const totalVolume = await factory.getTotalVolume();
  const totalYield = await factory.getTotalYieldGenerated();
  const totalLocked = await factory.getTotalUSDTLocked();

  console.log("📊 DEMO METRICS:");
  console.log("Total Escrows Created:", totalEscrows.toString());
  console.log("Total Volume Processed:", hre.ethers.formatUnits(totalVolume, 6), "USDT");
  console.log("Total Yield Generated:", hre.ethers.formatUnits(totalYield, 6), "USDT");
  console.log("Total USDT Locked:", hre.ethers.formatUnits(totalLocked, 6), "USDT");
  console.log("APY Rate: 4% (400 basis points)");
  console.log("");

  // ============ Save Deployment Info ============
  const deploymentInfo = {
    network: hre.network.name,
    chainId: (await hre.ethers.provider.getNetwork()).chainId.toString(),
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    contracts: {
      MockUSDT: usdtAddress,
      GaslessForwarder: forwarderAddress,
      TrustlessWorkFactory: factoryAddress,
    },
  };

  const deploymentsDir = path.join(__dirname, "../deployments");
  if (!fs.existsSync(deploymentsDir)) {
    fs.mkdirSync(deploymentsDir);
  }

  const filename = `${hre.network.name}-${Date.now()}.json`;
  fs.writeFileSync(
    path.join(deploymentsDir, filename),
    JSON.stringify(deploymentInfo, null, 2)
  );

  console.log("📄 Deployment info saved to:", filename, "\n");

  // ============ Summary ============
  console.log("═══════════════════════════════════════════════════");
  console.log("✨ DEPLOYMENT SUMMARY");
  console.log("═══════════════════════════════════════════════════");
  console.log("Network:", hre.network.name);
  console.log("Chain ID:", deploymentInfo.chainId);
  console.log("\n📍 CONTRACT ADDRESSES:");
  console.log("MockUSDT:              ", usdtAddress);
  console.log("GaslessForwarder:      ", forwarderAddress);
  console.log("TrustlessWorkFactory:  ", factoryAddress);
  console.log("═══════════════════════════════════════════════════\n");

  // ============ Verification Instructions ============
  console.log("🔍 TO VERIFY CONTRACTS ON SNOWTRACE:");
  console.log(`npx hardhat verify --network fuji ${usdtAddress}`);
  console.log(`npx hardhat verify --network fuji ${forwarderAddress}`);
  console.log(`npx hardhat verify --network fuji ${factoryAddress} ${forwarderAddress} ${usdtAddress}`);
  console.log("\n");

  // ============ Feature Highlights ============
  console.log("✨ FEATURE HIGHLIGHTS:");
  console.log("1️⃣ USDT Programmable Vaults - 4% APY on locked funds");
  console.log("2️⃣ Gasless USDT Payments - Users only need USDT, not AVAX");
  console.log("3️⃣ Cross-Border Freelance Highway - Instant international payments");
  console.log("4️⃣ TES-1 Standard - First USDT escrow standard on Avalanche\n");

  // ============ Next Steps ============
  console.log("📋 NEXT STEPS:");
  console.log("1. Update .env with contract addresses");
  console.log("2. Verify contracts on Snowtrace");
  console.log("3. Fund demo escrows and test yield generation");
  console.log("4. Build frontend dashboard\n");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
