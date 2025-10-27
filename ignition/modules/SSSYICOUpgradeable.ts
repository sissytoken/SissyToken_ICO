import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";
import SSSYTokenModule from "./SSSYToken.js";

const SSSYICOUpgradeableModule = buildModule("SSSYICOUpgradeable", (m) => {
  // Import the SSSY Token contract from environment
  const sssyToken = m.contractAt("SSSYToken", process.env.SISSY_TOKEN!);
  
  // Get the deployer address as the initial owner
  const initialOwner = process.env.OWNER_TEST_ACCOUNT || m.getAccount(0);
  const finalOwner = process.env.OWNER_ACCOUNT || m.getAccount(1);
  
  // ✅ Chainlink Price Feed Addresses for Polygon Mainnet
  // MATIC/USD: https://docs.chain.link/data-feeds/price-feeds/addresses?network=polygon
  const maticUsdPriceFeed = m.getParameter(
    "maticUsdPriceFeed", 
    "0xAB594600376Ec9fD91F8e885dADF0CE036862dE0"
  );
  
  // GBP/USD: https://docs.chain.link/data-feeds/price-feeds/addresses?network=polygon
  const gbpUsdPriceFeed = m.getParameter(
    "gbpUsdPriceFeed", 
    "0x099a2540848573e94fb1Ca0Fa420b00acbBc845a"
  );
  
  // Deploy the implementation contract
  const sssyICOImplementation = m.contract("SSSYICOUpgradeable", [], { id: "SSSYICOImplementation" });
  
  // Deploy the ERC1967 Proxy
  const sssyICOProxy = m.contract("ERC1967ProxyWrapper", [
    sssyICOImplementation,
    m.encodeFunctionCall(sssyICOImplementation, "initialize", [
      sssyToken,
      initialOwner
    ])
  ], { id: "SSSYICOProxy" });
  
  // Get the proxy as the upgradeable contract interface
  const sssyICO = m.contractAt("SSSYICOUpgradeable", sssyICOProxy, { id: "SSSYICO" });

  // ✅ Setup POL Payment System
  // Set both price feeds (this also enables POL payments automatically)
  m.call(sssyICO, "setPriceFeeds", [maticUsdPriceFeed, gbpUsdPriceFeed], { from: initialOwner });

  m.call(sssyICO, "transferOwnership", [finalOwner], { from: initialOwner });

  // // ✅ Mint 100 SSSY tokens to ICO contract for testing
  // const tokensForICO = 100n * 10n**18n; // 100 tokens
  // m.call(sssyToken, "mint", [sssyICO, tokensForICO], { from: initialOwner });

  return { 
    sssyToken, 
    sssyICO, 
    sssyICOImplementation, 
    sssyICOProxy
  };
});

export default SSSYICOUpgradeableModule;
