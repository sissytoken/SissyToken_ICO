import type { HardhatUserConfig } from "hardhat/config";

import hardhatToolboxViemPlugin from "@nomicfoundation/hardhat-toolbox-viem";
import { configVariable } from "hardhat/config";
import * as dotenv from "dotenv";

// Load environment variables from .env file
dotenv.config();

const config: HardhatUserConfig = {
  plugins: [hardhatToolboxViemPlugin],
  
  solidity: {
    profiles: {
      default: {
        version: "0.8.28",
        settings: {
          optimizer: {
            enabled: true,
            runs: 2000,
          },
        },
      },
      production: {
        version: "0.8.28",
        settings: {
          optimizer: {
            enabled: true,
            runs: 2000,
          },
        },
      },
    },
  },

// Use 'verify' instead of 'etherscan' in Hardhat 3
verify: {
  etherscan: {
    apiKey: configVariable("ETHEREUM_API"),
  },
},

  networks: {
    // Local Hardhat networks with multichain support
    hardhatMainnet: {
      type: "edr-simulated",
      chainType: "l1",
    },
    
    hardhatPolygon: {
      type: "edr-simulated", 
      chainType: "l1",
    },

    // Live networks
    sepolia: {
      type: "http",
      chainType: "l1",
      url: configVariable("RPC_PROVIDER_SEPOLIA"),
      accounts: [configVariable("TEST_PRIVATE_KEY")],
    },

    amoy: {
      type: "http",
      chainType: "l1",
      url: configVariable("RPC_PROVIDER_AMOY"),
      accounts: [configVariable("TEST_PRIVATE_KEY")],
    },

    // Commented mainnet networks for future use
    // mainnet: {
    //   type: "http",
    //   chainType: "l1", 
    //   url: configVariable("ETHEREUM_MAINNET"),
    //   accounts: [configVariable("TEST_PRIVATE_KEY")],
    // },

    polygon: {
      type: "http",
      chainType: "l1",
      url: configVariable("POLYGON_MAINNET"), 
      accounts: [configVariable("TEST_PRIVATE_KEY")],
    },
    
    polygonMumbai: {
      type: "http",
      chainType: "l1",
      url: configVariable("POLYGON_MUMBAI"), 
      accounts: [configVariable("TEST_PRIVATE_KEY")],
    },
  },
};

export default config;
