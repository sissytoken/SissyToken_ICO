import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const SSSYTokenModule = buildModule("SSSYToken", (m) => {
  // Get the initial owner from environment variable
  const initialOwner = process.env.OWNER_ACCOUNT || m.getAccount(0);
  
  // Deploy the SSSY Token contract
  const sssyToken = m.contract("SSSYToken", [initialOwner]);
  
  // Note: No initial minting - owner will mint tokens manually after deployment

  return { sssyToken };
});

export default SSSYTokenModule;
