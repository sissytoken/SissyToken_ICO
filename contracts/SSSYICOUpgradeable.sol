// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/**
 * @title SSSY Token ICO Contract (Upgradeable)
 * @dev Upgradeable ICO contract for SISSY token with 6-month duration and POL payment support
 * Token Price: Configurable GBP equivalent per SSSY token
 * ICO Duration: 6 months (180 days)
 * Users send POL (Polygon native token) to buy tokens with real-time price conversion
 * 
 * Features:
 * - POL payment support with Chainlink price feeds
 * - Circuit breaker price protection
 * - Dynamic pricing configuration
 * - Emergency pause functionality
 * 
 * Gas Optimizations:
 * - Packed structs for storage efficiency
 * - Bitwise operations where applicable
 * - Custom errors instead of require strings
 * - Efficient event emissions
 * - Optimized loops and calculations
 */
contract SSSYICOUpgradeable is 
    Initializable, 
    OwnableUpgradeable, 
    ReentrancyGuardUpgradeable, 
    PausableUpgradeable,
    UUPSUpgradeable 
{
    // ======================
    // PACKED STORAGE LAYOUT
    // ======================
    
    /// @dev ICO configuration struct with 18 decimal precision
    struct ICOConfig {
        uint256 tokenPriceGbp;      // 1 GBP in wei (18 decimals)
        uint256 icoDuration;        // Duration in seconds
        uint256 minPurchase;        // Min tokens (18 decimals)
        uint256 maxPurchase;        // Max tokens (18 decimals)
    }
    
    /// @dev Packed ICO state struct (fits in one storage slot)
    struct ICOState {
        uint128 tokensSold;         // Tokens sold (16 bytes)
        uint64 icoStartTime;        // Start timestamp (8 bytes)
        uint32 totalParticipants;   // Number of unique buyers (4 bytes)
        bool icoFinalized;          // ICO finalization status (1 byte)
        bool icoActive;             // ICO active status (1 byte)
        // 2 bytes padding
    }
    
    // ======================
    // STORAGE VARIABLES
    // ======================
    
    IERC20 public sssyToken;
    
    // Chainlink Price Feeds
    AggregatorV3Interface public maticUsdPriceFeed; // MATIC/USD price feed
    AggregatorV3Interface public gbpUsdPriceFeed;   // GBP/USD price feed
    bool public usePolPayments; // Enable/disable POL payments
    
    // Price validation settings
    uint256 public constant MAX_PRICE_DEVIATION = 50; // 50% max price change
    uint256 public constant PRICE_TIMEOUT = 1800; // 30 minutes max age
    uint256 public constant MIN_MATIC_PRICE = 1e6; // $0.01 minimum
    uint256 public constant MAX_MATIC_PRICE = 1000e8; // $1000 maximum
    uint256 public constant MIN_GBP_PRICE = 50e6; // $0.50 minimum GBP/USD
    uint256 public constant MAX_GBP_PRICE = 500e6; // $5.00 maximum GBP/USD
    
    // Circuit breaker storage
    mapping(address => uint256) private lastValidPrices;
    mapping(address => uint256) private lastPriceUpdateTime;
    
    ICOConfig public icoConfig;
    ICOState public icoState;
    
    uint256 public constant TOKENS_FOR_SALE = 2_000_000e18; // 2M tokens
    
    // ✅ Separate tracking for different currencies
    uint256 public totalFundsRaised;     // Total GBP equivalent raised
    uint256 public totalPolRaised;       // Total POL raised
    
    // Mappings
    mapping(address => uint256) public purchasedTokens;
    
    // ======================
    // EVENTS
    // ======================
    
    event TokensPurchased(
        address indexed buyer, 
        uint256 tokensAmount, 
        uint256 ethAmount, 
        uint256 gbpEquivalent
    );
    event ICOFinalized(uint256 tokensSold, uint256 fundsRaised);

    event FundsWithdrawn(address indexed owner, uint256 amount);
    event UnsoldTokensWithdrawn(address indexed owner, uint256 amount);

    event ICOConfigUpdated(ICOConfig newConfig);
    event TokenPriceUpdated(uint256 oldPrice, uint256 newPrice);
    event TokensPurchasedWithPOL(address indexed buyer, uint256 polAmount, uint256 gbpEquivalent, uint256 tokenAmount);
    event MaticPriceFeedUpdated(address indexed newPriceFeed);
    event GbpPriceFeedUpdated(address indexed newPriceFeed);
    event POLPaymentsToggled(bool enabled);
    
    // ======================
    // CUSTOM ERRORS
    // ======================
    
    error ICONotActive();
    error ICOAlreadyFinalized();
    error InsufficientTokensAvailable();
    error InvalidPurchaseAmount();


    error TransferFailed();
    error InvalidConfiguration();
    error ZeroAddress();
    error ICONotEnded();
    
    // ======================
    // MODIFIERS
    // ======================
    
    modifier onlyDuringICO() {
        ICOState memory state = icoState;
        if (!state.icoActive || 
            block.timestamp < state.icoStartTime || 
            block.timestamp > state.icoStartTime + icoConfig.icoDuration ||
            state.icoFinalized) {
            revert ICONotActive();
        }
        _;
    }
    

    
    // ======================
    // INITIALIZATION
    // ======================
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }
    
    function initialize(
        address _sssyToken,
        address _initialOwner
    ) public initializer {
        if (_sssyToken == address(0) || _initialOwner == address(0)) {
            revert ZeroAddress();
        }
        
        __Ownable_init(_initialOwner);
        __ReentrancyGuard_init();
        __Pausable_init();
        __UUPSUpgradeable_init();
        
        sssyToken = IERC20(_sssyToken);
        
        // Initialize configuration with 18 decimal precision
        icoConfig = ICOConfig({
            tokenPriceGbp: 1e18,     // 1 GBP
            icoDuration: 180 days,   // 6 months
            minPurchase: 1e16,       // 0.01 tokens (18 decimals)
            maxPurchase: 10000e18    // 10,000 tokens (18 decimals)
        });
        
        // Initialize packed state
        icoState = ICOState({
            tokensSold: 0,
            icoStartTime: uint64(block.timestamp),
            totalParticipants: 0,
            icoFinalized: false,
            icoActive: true
        });
    }
    
    // ======================
    // CORE FUNCTIONS
    // ======================
    
    
    /**
     * @dev Buy SSSY tokens with POL (native token)
     * Converts POL to GBP equivalent using Chainlink price feed
     * @param polAmount Amount of POL being sent
     */
    function buyTokensWithPOL(uint256 polAmount) external payable onlyDuringICO nonReentrant whenNotPaused {
        if (!usePolPayments) revert InvalidConfiguration();
        if (msg.value == 0 || msg.value != polAmount) revert InvalidPurchaseAmount();
        
        // Calculate GBP equivalent using POL/USD price feed
        uint256 gbpEquivalent = calculateGBPEquivalent(polAmount);
        
        // Calculate SSSY tokens based on GBP equivalent
        uint256 tokensToBuy = (gbpEquivalent * 1e18) / icoConfig.tokenPriceGbp;
        
        // Validate purchase bounds (direct 18 decimal amounts)
        uint256 minTokens = icoConfig.minPurchase;
        uint256 maxTokens = icoConfig.maxPurchase;
        
        if (tokensToBuy < minTokens || tokensToBuy > maxTokens) {
            revert InvalidPurchaseAmount();
        }
        
        // Check if enough tokens available
        if (icoState.tokensSold + tokensToBuy > TOKENS_FOR_SALE) {
            revert InsufficientTokensAvailable();
        }
        
        // Update state efficiently
        bool isNewParticipant = purchasedTokens[msg.sender] == 0;
        
        icoState.tokensSold = uint128(icoState.tokensSold + tokensToBuy);
        if (isNewParticipant) {
            icoState.totalParticipants = icoState.totalParticipants + 1;
        }
        
        totalFundsRaised += gbpEquivalent;
        totalPolRaised += polAmount;
        purchasedTokens[msg.sender] += tokensToBuy;
        
        // Transfer SSSY tokens to buyer
        if (!sssyToken.transfer(msg.sender, tokensToBuy)) {
            revert TransferFailed();
        }
        
        emit TokensPurchasedWithPOL(msg.sender, polAmount, gbpEquivalent, tokensToBuy);
    }
    
    /**
     * @dev Get price with circuit breaker validation
     * @param priceFeed The price feed to query
     * @return price The validated price
     * @return updatedAt Timestamp of last update
     */
    function getPriceWithCircuitBreaker(
        AggregatorV3Interface priceFeed
    ) internal view returns (uint256 price, uint256 updatedAt) {
        (, int256 rawPrice,, uint256 timestamp,) = priceFeed.latestRoundData();
        
        price = uint256(rawPrice);
        updatedAt = timestamp;
        
        // Check staleness
        if (block.timestamp - updatedAt > PRICE_TIMEOUT || rawPrice <= 0) {
            revert InvalidConfiguration();
        }
        
        // Check bounds based on feed type
        if (address(priceFeed) == address(maticUsdPriceFeed)) {
            if (price < MIN_MATIC_PRICE || price > MAX_MATIC_PRICE) {
                revert InvalidConfiguration();
            }
        } else if (address(priceFeed) == address(gbpUsdPriceFeed)) {
            if (price < MIN_GBP_PRICE || price > MAX_GBP_PRICE) {
                revert InvalidConfiguration();
            }
        }
        
        // Check circuit breaker (simplified for view function)
        uint256 lastPrice = lastValidPrices[address(priceFeed)];
        if (lastPrice > 0) {
            uint256 deviation = price > lastPrice 
                ? ((price - lastPrice) * 100) / lastPrice
                : ((lastPrice - price) * 100) / lastPrice;
                
            if (deviation > MAX_PRICE_DEVIATION) {
                revert InvalidConfiguration(); // Price moved too much
            }
        }
    }
    
    /**
     * @dev Calculate GBP equivalent for given POL amount using Chainlink price feeds
     * @param polAmount Amount of POL in wei
     * @return gbpEquivalent GBP equivalent amount (18 decimals)
     */
    function calculateGBPEquivalent(uint256 polAmount) public view returns (uint256 gbpEquivalent) {
        // ✅ Validate input
        if (polAmount == 0) revert InvalidPurchaseAmount();
        if (address(maticUsdPriceFeed) == address(0) || address(gbpUsdPriceFeed) == address(0)) {
            revert InvalidConfiguration();
        }
        
        // ✅ Get prices with circuit breaker validation
        (uint256 maticPrice,) = getPriceWithCircuitBreaker(maticUsdPriceFeed);
        (uint256 gbpPrice,) = getPriceWithCircuitBreaker(gbpUsdPriceFeed);
        
        // ✅ Handle decimals properly - get actual decimals from feeds
        uint8 maticDecimals = maticUsdPriceFeed.decimals();
        uint8 gbpDecimals = gbpUsdPriceFeed.decimals();
        
        // ✅ Normalize to 18 decimals for consistent calculation
        uint256 normalizedMaticPrice = maticPrice * (10**(18 - maticDecimals));
        uint256 normalizedGbpPrice = gbpPrice * (10**(18 - gbpDecimals));
        
        // ✅ Calculate: (polAmount * maticPrice) / gbpPrice
        // polAmount: 18 decimals
        // normalizedMaticPrice: 18 decimals  
        // normalizedGbpPrice: 18 decimals
        uint256 polValueUsd = (polAmount * normalizedMaticPrice) / 1e18;
        gbpEquivalent = (polValueUsd * 1e18) / normalizedGbpPrice;
        
        // ✅ Minimum GBP check to prevent dust
        if (gbpEquivalent == 0) revert InvalidPurchaseAmount();
    }
    
    // ======================
    // ADMIN FUNCTIONS
    // ======================
    

    
    /**
     * @dev Update ICO configuration
     * @param _newConfig New configuration parameters
     */
    function updateICOConfig(ICOConfig calldata _newConfig) external onlyOwner {
        if (_newConfig.tokenPriceGbp == 0 || 
            _newConfig.icoDuration == 0 ||
            _newConfig.minPurchase == 0 ||
            _newConfig.maxPurchase == 0 ||
            _newConfig.minPurchase > _newConfig.maxPurchase) {
            revert InvalidConfiguration();
        }
        
        icoConfig = _newConfig;
        emit ICOConfigUpdated(_newConfig);
    }
    
    /**
     * @dev Update token price in GBP (only owner)
     * @param newPrice New price in GBP (18 decimals)
     * Example: 1.25e18 means 1.25 GBP = 1 SSSY token
     */
    function updateTokenPrice(uint256 newPrice) external onlyOwner {
        if (newPrice == 0) revert InvalidConfiguration();
        
        uint256 oldPrice = icoConfig.tokenPriceGbp;
        icoConfig.tokenPriceGbp = uint128(newPrice);
        
        emit TokenPriceUpdated(oldPrice, newPrice);
    }
    

    
    /**
     * @dev Finalize the ICO
     */
    function finalizeICO() external onlyOwner {
        ICOState memory state = icoState;
        
        if (state.icoFinalized) revert ICOAlreadyFinalized();
        if (block.timestamp < state.icoStartTime + icoConfig.icoDuration && 
            state.tokensSold < TOKENS_FOR_SALE) {
            revert ICONotEnded();
        }
        
        icoState.icoFinalized = true;
        icoState.icoActive = false;
        
        emit ICOFinalized(state.tokensSold, totalFundsRaised);
    }
    
    
    /**
     * @dev Withdraw unsold tokens (only after ICO finalization)
     */
    function withdrawUnsoldTokens() external onlyOwner {
        if (!icoState.icoFinalized) revert ICONotActive();
        
        uint256 unsoldTokens = sssyToken.balanceOf(address(this));
        if (unsoldTokens == 0) return;
        
        if (!sssyToken.transfer(owner(), unsoldTokens)) {
            revert TransferFailed();
        }
        
        emit UnsoldTokensWithdrawn(owner(), unsoldTokens);
    }
    
    /**
     * @dev Emergency withdraw (only owner)
     */
    function emergencyWithdraw() external onlyOwner {
        // Withdraw all SSSY tokens
        uint256 sssyBalance = sssyToken.balanceOf(address(this));
        if (sssyBalance > 0) {
            if (!sssyToken.transfer(owner(), sssyBalance)) {
                revert TransferFailed();
            }
        }
        
    }
    
    // ======================
    // VIEW FUNCTIONS
    // ======================
    
    /**
     * @dev Get comprehensive ICO information
     */
    function getICOInfo() external view returns (
        uint256 _icoStartTime,
        uint256 _icoEndTime,
        uint256 _tokensSold,
        uint256 _tokensRemaining,
        uint256 _totalFundsRaised,
        uint256 _totalParticipants,
        bool _icoFinalized,
        bool _icoActive
    ) {
        ICOState memory state = icoState;
        ICOConfig memory config = icoConfig;
        
        return (
            state.icoStartTime,
            state.icoStartTime + config.icoDuration,
            state.tokensSold,
            TOKENS_FOR_SALE - state.tokensSold,
            totalFundsRaised,
            state.totalParticipants,
            state.icoFinalized,
            state.icoActive && 
            block.timestamp >= state.icoStartTime && 
            block.timestamp <= state.icoStartTime + config.icoDuration && 
            !state.icoFinalized
        );
    }
    
    /**
     * @dev Get current ICO configuration
     */
    function getICOConfig() external view returns (ICOConfig memory) {
        return icoConfig;
    }
    
    /**
     * @dev Get current ICO state
     */
    function getICOState() external view returns (ICOState memory) {
        return icoState;
    }
    
    /**
     * @dev Get purchase limits in actual token amounts
     */
    function getPurchaseLimits() external view returns (uint256 minTokens, uint256 maxTokens) {
        ICOConfig memory config = icoConfig;
        return (
            config.minPurchase,
            config.maxPurchase
        );
    }
    
    /**
     * @dev Get current token price in GBP
     */
    function getTokenPrice() external view returns (uint256) {
        return icoConfig.tokenPriceGbp;
    }
    
    /**
     * @dev Set MATIC/USD price feed address (only owner)
     * @param _maticUsdPriceFeed Address of the Chainlink MATIC/USD price feed
     */
    function setMaticPriceFeed(address _maticUsdPriceFeed) external onlyOwner {
        if (_maticUsdPriceFeed != address(0)) {
            maticUsdPriceFeed = AggregatorV3Interface(_maticUsdPriceFeed);
        }
        emit MaticPriceFeedUpdated(_maticUsdPriceFeed);
    }
    
    /**
     * @dev Set GBP/USD price feed address (only owner)
     * @param _gbpUsdPriceFeed Address of the Chainlink GBP/USD price feed
     */
    function setGbpPriceFeed(address _gbpUsdPriceFeed) external onlyOwner {
        if (_gbpUsdPriceFeed != address(0)) {
            gbpUsdPriceFeed = AggregatorV3Interface(_gbpUsdPriceFeed);
        }
        emit GbpPriceFeedUpdated(_gbpUsdPriceFeed);
    }
    
    /**
     * @dev Set both price feeds at once (only owner)
     * @param _maticUsdPriceFeed Address of the Chainlink MATIC/USD price feed
     * @param _gbpUsdPriceFeed Address of the Chainlink GBP/USD price feed
     */
    function setPriceFeeds(address _maticUsdPriceFeed, address _gbpUsdPriceFeed) external onlyOwner {
        if (_maticUsdPriceFeed != address(0)) {
            maticUsdPriceFeed = AggregatorV3Interface(_maticUsdPriceFeed);
            emit MaticPriceFeedUpdated(_maticUsdPriceFeed);
            
            // Initialize circuit breaker with current price
            try maticUsdPriceFeed.latestRoundData() returns (
                uint80, int256 price, uint256, uint256 updatedAt, uint80
            ) {
                if (price > 0) {
                    lastValidPrices[_maticUsdPriceFeed] = uint256(price);
                    lastPriceUpdateTime[_maticUsdPriceFeed] = updatedAt;
                }
            } catch {
                // Ignore if price feed is not ready
            }
        }
        
        if (_gbpUsdPriceFeed != address(0)) {
            gbpUsdPriceFeed = AggregatorV3Interface(_gbpUsdPriceFeed);
            emit GbpPriceFeedUpdated(_gbpUsdPriceFeed);
            
            // Initialize circuit breaker with current price
            try gbpUsdPriceFeed.latestRoundData() returns (
                uint80, int256 price, uint256, uint256 updatedAt, uint80
            ) {
                if (price > 0) {
                    lastValidPrices[_gbpUsdPriceFeed] = uint256(price);
                    lastPriceUpdateTime[_gbpUsdPriceFeed] = updatedAt;
                }
            } catch {
                // Ignore if price feed is not ready
            }
        }
        
        // Enable POL payments if both feeds are set
        if (_maticUsdPriceFeed != address(0) && _gbpUsdPriceFeed != address(0)) {
            usePolPayments = true;
            emit POLPaymentsToggled(true);
        }
    }
    
    /**
     * @dev Toggle POL payments on/off (only owner)
     * @param _enabled Whether to enable POL payments
     */
    function togglePOLPayments(bool _enabled) external onlyOwner {
        usePolPayments = _enabled;
        emit POLPaymentsToggled(_enabled);
    }
    
    /**
     * @dev Pause ICO (only owner)
     */
    function pause() external onlyOwner {
        _pause();
    }
    
    /**
     * @dev Unpause ICO (only owner)
     */
    function unpause() external onlyOwner {
        _unpause();
    }
    
    /**
     * @dev Withdraw POL funds to owner (only owner)
     */
    function withdrawPOL() external onlyOwner nonReentrant {
        uint256 polBalance = address(this).balance;
        if (polBalance == 0) revert InvalidConfiguration();
        
        payable(owner()).transfer(polBalance);
        emit FundsWithdrawn(owner(), polBalance);
    }
    
    /**
     * @dev Preview POL purchase (without executing)
     * @param polAmount Amount of POL to preview
     * @return gbpEquivalent GBP equivalent
     * @return tokenAmount SSSY tokens that would be received
     * @return isValid Whether the purchase would be valid
     */
    function previewPOLPurchase(uint256 polAmount) external view returns (
        uint256 gbpEquivalent,
        uint256 tokenAmount,
        bool isValid
    ) {
        if (!usePolPayments || polAmount == 0) {
            return (0, 0, false);
        }
        
        try this.calculateGBPEquivalent(polAmount) returns (uint256 gbp) {
            gbpEquivalent = gbp;
            tokenAmount = (gbp * 1e18) / icoConfig.tokenPriceGbp;
            
            // Check if within purchase limits (direct 18 decimal amounts)
            uint256 minTokens = icoConfig.minPurchase;
            uint256 maxTokens = icoConfig.maxPurchase;
            
            isValid = tokenAmount >= minTokens && tokenAmount <= maxTokens;
        } catch {
            return (0, 0, false);
        }
    }
    
    /**
     * @dev Get current MATIC price in USD (8 decimals)
     * @return price MATIC price in USD
     * @return updatedAt Timestamp of last price update
     */
    function getCurrentMaticPrice() external view returns (int256 price, uint256 updatedAt) {
        if (address(maticUsdPriceFeed) != address(0)) {
            (, price, , updatedAt, ) = maticUsdPriceFeed.latestRoundData();
        }
    }
    
    /**
     * @dev Get current GBP price in USD (8 decimals)
     * @return price GBP price in USD
     * @return updatedAt Timestamp of last price update
     */
    function getCurrentGbpPrice() external view returns (int256 price, uint256 updatedAt) {
        if (address(gbpUsdPriceFeed) != address(0)) {
            (, price, , updatedAt, ) = gbpUsdPriceFeed.latestRoundData();
        }
    }
    
    /**
     * @dev Get circuit breaker status for price feeds
     * @return maticLastPrice Last valid MATIC price
     * @return maticLastUpdate Time of last MATIC price update
     * @return gbpLastPrice Last valid GBP price
     * @return gbpLastUpdate Time of last GBP price update
     */
    function getCircuitBreakerStatus() external view returns (
        uint256 maticLastPrice,
        uint256 maticLastUpdate,
        uint256 gbpLastPrice,
        uint256 gbpLastUpdate
    ) {
        maticLastPrice = lastValidPrices[address(maticUsdPriceFeed)];
        maticLastUpdate = lastPriceUpdateTime[address(maticUsdPriceFeed)];
        gbpLastPrice = lastValidPrices[address(gbpUsdPriceFeed)];
        gbpLastUpdate = lastPriceUpdateTime[address(gbpUsdPriceFeed)];
    }
    
    /**
     * @dev Get detailed funding statistics
     * @return polRaised Total POL raised
     * @return fundsRaised Total GBP equivalent raised
     */
    function getFundingStats() external view returns (
        uint256 polRaised,
        uint256 fundsRaised
    ) {
        return (totalPolRaised, totalFundsRaised);
    }
    
    // ======================
    // UPGRADE FUNCTIONS
    // ======================
    
    /**
     * @dev Authorize upgrade (only owner)
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}
    
    /**
     * @dev Get implementation version
     */
    function version() external pure returns (string memory) {
        return "1.0.0";
    }
    
    // ======================
    // RECEIVE FUNCTION
    // ======================
    
    /**
     * @dev Receive function disabled - use buyTokens() function
     */
    receive() external payable {
        revert("Use buyTokens(gbpAmount) function");
    }
}
