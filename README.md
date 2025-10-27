# SISSY Token ICO

A comprehensive Initial Coin Offering (ICO) system for the SISSY Token (SSSY) on the Polygon blockchain.

## 📋 Token Information

- **Token Name**: SISSY Token
- **Symbol**: SSSY
- **Total Supply**: 2,000,000 SSSY
- **Decimals**: 18
- **Blockchain**: Polygon
- **Token Price**: £1 per SSSY token (1:1 conversion)

## 🎯 ICO Details

- **ICO Duration**: 6 months (180 days)
- **Tokens for Sale**: 1,500,000 SSSY (75% of total supply)
- **Minimum Purchase**: 10 SSSY tokens
- **Maximum Purchase**: 10,000 SSSY tokens per transaction
- **Pricing Model**: Direct 1 GBP = 1 SSSY token (no conversion required)

## 🏗️ Architecture

### Smart Contracts

1. **SSSYToken.sol** - ERC20 token contract with additional features:
   - Pausable transfers
   - Burnable tokens
   - Owner controls

2. **SSSYICO.sol** - Basic ICO contract with features:
   - Whitelist functionality
   - GBP pricing via configurable rate
   - 6-month duration
   - Emergency controls

3. **SSSYICOUpgradeable.sol** - **RECOMMENDED** Upgradeable ICO contract with:
   - **UUPS Proxy Pattern** for upgradeability
   - **Gas Optimized** with packed structs and efficient storage
   - **Latest Solidity Standards** (0.8.28)
   - Enhanced security with custom errors
   - Comprehensive admin controls
   - Participant tracking
   - Configurable ICO parameters

## 🚀 Deployment

### Prerequisites

1. Node.js v22 or later
2. Hardhat v3
3. Polygon network access

### Setup

1. **Install Dependencies**:
   ```bash
   npm install
   ```

2. **Set Environment Variables**:
   Create a `.env` file:
   ```env
   # Private key for deployment
   TEST_PRIVATE_KEY=your_private_key_here
   
   # RPC URLs
   RPC_PROVIDER_POLYGON=https://polygon-rpc.com
   RPC_PROVIDER_AMOY=https://rpc-amoy.polygon.technology
   
   # Optional: For contract verification
   POLYGON_API=your_polygonscan_api_key
   ```

3. **Configure GBP Rate**:
   Update the GBP to Wei conversion rate in deployment parameters or contract.

### Deploy to Polygon

1. **Compile Contracts**:
   ```bash
   npx hardhat compile
   ```

2. **Deploy Token**:
   ```bash
   npx hardhat ignition deploy ./ignition/modules/SSSYToken.ts --network polygon
   ```

3. **Deploy Upgradeable ICO (Recommended)**:
   ```bash
   npx hardhat ignition deploy ./ignition/modules/SSSYICOUpgradeable.ts --network polygon
   ```

4. **Alternative: Deploy Basic ICO**:
   ```bash
   npx hardhat ignition deploy ./ignition/modules/SSSYICO.ts --network polygon --parameters '{"gbpToWeiRate":"1000000000000000"}'
   ```

   Note: The upgradeable ICO uses direct GBP amounts, while the basic ICO still needs GBP/ETH rate.

## 🧪 Testing

### Run All Tests

```bash
npx hardhat test
```

### Run Specific Tests

```bash
# Solidity tests (fast fuzz testing)
npx hardhat test --grep "SSSYTokenTest"

# TypeScript integration tests
npx hardhat test test/SSSYToken.ts
```

## 💰 GBP Token Integration

The upgradeable ICO uses direct GBP token amounts with simple 1:1 conversion.

### How It Works

- Users call `buyTokens(gbpAmount)` with the GBP amount they want to spend
- 1 GBP = 1 SSSY token (no conversion calculations needed)
- The contract handles GBP token transfers internally

### Usage Example

```solidity
// Buy 100 SSSY tokens with 100 GBP
sssyICO.buyTokens(100 * 10**18); // 100 GBP in wei format

// Calculate tokens for GBP amount
uint256 tokens = sssyICO.calculateTokenAmount(gbpAmount); // Always 1:1
```

## 🔧 ICO Management

### Owner Functions

1. **Whitelist Management**:
   ```solidity
   // Add addresses to whitelist
   sssyICO.addToWhitelist([address1, address2, ...]);
   
   // Remove addresses from whitelist
   sssyICO.removeFromWhitelist([address1, address2, ...]);
   ```

2. **Rate Updates**:
   ```solidity
   // Update GBP to Wei rate
   sssyICO.updateGBPRate(newRate);
   ```

3. **ICO Finalization**:
   ```solidity
   // Finalize ICO (after 6 months or when sold out)
   sssyICO.finalizeICO();
   
   // Withdraw raised funds
   sssyICO.withdrawFunds();
   
   // Withdraw unsold tokens
   sssyICO.withdrawUnsoldTokens();
   ```

### User Functions

1. **Buy Tokens**:
   ```solidity
   // Send ETH to buy SSSY tokens
   sssyICO.buyTokens{value: ethAmount}();
   ```

2. **Check Purchase Amount**:
   ```solidity
   // Calculate tokens for ETH amount
   uint256 tokens = sssyICO.calculateTokenAmount(ethAmount);
   ```

## 📊 ICO Information

Get current ICO status:
```solidity
(
    uint256 startTime,
    uint256 endTime,
    uint256 tokensSold,
    uint256 tokensRemaining,
    uint256 fundsRaised,
    bool finalized,
    bool active
) = sssyICO.getICOInfo();
```

## 🔒 Security Features

### Standard Security
- **ReentrancyGuard**: Prevents reentrancy attacks
- **Ownable**: Access control for administrative functions
- **Pausable**: Emergency pause functionality for token transfers
- **Whitelist**: Only approved addresses can participate
- **Purchase Limits**: Min/max purchase amounts to prevent manipulation
- **Time Lock**: ICO has fixed duration

### Upgradeable Contract Additional Security
- **UUPS Proxy Pattern**: Secure upgradeability with owner-only authorization
- **Initializer Protection**: Prevents re-initialization attacks
- **Storage Layout Protection**: Prevents storage collisions during upgrades
- **Custom Errors**: Gas-efficient error handling with specific error types
- **Packed Structs**: Optimized storage layout to prevent storage conflicts

## 📁 File Structure

```
contracts/
├── SSSYToken.sol          # ERC20 token contract
├── SSSYICO.sol           # ICO contract
├── SSSYToken.t.sol       # Solidity tests for token
└── SSSYICO.t.sol         # Solidity tests for ICO

ignition/modules/
├── SSSYToken.ts          # Token deployment script
└── SSSYICO.ts           # ICO deployment script

test/
├── SSSYToken.ts          # TypeScript tests for token
└── SSSYICO.ts           # TypeScript tests for ICO
```

## 🌐 Network Configuration

The project supports multiple networks:

- **Polygon Mainnet**: Production deployment
- **Polygon Amoy**: Testnet deployment
- **Hardhat Local**: Development and testing

## ⚠️ Important Notes

1. **GBP Integration**: The upgradeable ICO requires integration with a GBP token contract for production use.
2. **Whitelist**: Users must be whitelisted before they can purchase tokens.
3. **Gas Optimization**: Contracts are optimized for gas efficiency on Polygon.
4. **Security**: All contracts have been designed with security best practices.
5. **Upgradeability**: The upgradeable contract allows for future improvements while maintaining state.
6. **Version Control**: Always verify contract versions before upgrades.

## 🔄 Contract Upgradeability

The `SSSYICOUpgradeable` contract supports safe upgrades through the UUPS pattern:

### Upgrade Process
1. Deploy new implementation contract
2. Call `upgradeToAndCall()` as the contract owner
3. Verify upgrade success and functionality

### Upgrade Safety
- Only contract owner can authorize upgrades
- Storage layout is protected against conflicts
- Previous state and balances are preserved
- Upgrade can include initialization of new features

### Gas Optimizations

The upgradeable contract includes several gas optimizations:

1. **Packed Structs**: Configuration and state data packed into single storage slots
2. **Efficient Loops**: Unchecked increments and optimized iterations
3. **Custom Errors**: Gas-efficient error handling vs. require strings
4. **Storage Reads**: Minimal SLOAD operations with memory caching
5. **Bitwise Operations**: Efficient calculations where applicable

## 📞 Support

For technical support or questions about the SISSY Token ICO system, please refer to the smart contract documentation or contact the development team.

---

*Built with Hardhat v3, OpenZeppelin contracts, and deployed on Polygon blockchain.*