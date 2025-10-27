// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Pausable.sol";

/**
 * @title SSSY Token
 * @dev ERC20 Token for SISSY ICO
 * Total Supply: 2,000,000 SSSY
 * Ticker: SSSY
 */
contract SSSYToken is ERC20, Ownable, ERC20Pausable {
    uint256 public totalSupplyCap = 2_000_000 * 10**18; // 2 million tokens (mutable)
    
    event TokensMinted(address indexed to, uint256 amount);
    event TokensBurned(address indexed from, uint256 amount);
    event CapIncreased(uint256 oldCap, uint256 newCap);
    
    constructor(address initialOwner) 
        ERC20("SISSY", "SSSY") 
        Ownable(initialOwner) 
    {
        // No initial mint - owner will mint as needed
    }
    
    /**
     * @dev Increase the total supply cap (only owner)
     * @param newCap New total supply cap
     */
    function increaseCap(uint256 newCap) public onlyOwner {
        require(newCap > totalSupplyCap, "New cap must be greater than current cap");
        uint256 oldCap = totalSupplyCap;
        totalSupplyCap = newCap;
        emit CapIncreased(oldCap, newCap);
    }
    
    /**
     * @dev Mint new tokens (only owner)
     * @param to Address to mint tokens to
     * @param amount Amount of tokens to mint
     */
    function mint(address to, uint256 amount) public onlyOwner {
        require(totalSupply() + amount <= totalSupplyCap, "Exceeds total supply cap");
        _mint(to, amount);
        emit TokensMinted(to, amount);
    }
    
    /**
     * @dev Pause token transfers (emergency function)
     */
    function pause() public onlyOwner {
        _pause();
    }
    
    /**
     * @dev Unpause token transfers
     */
    function unpause() public onlyOwner {
        _unpause();
    }
    
    /**
     * @dev Burn tokens from sender's account
     */
    function burn(uint256 amount) public {
        _burn(_msgSender(), amount);
        emit TokensBurned(_msgSender(), amount);
    }
    
    /**
     * @dev Burn tokens from specified account (requires allowance)
     */
    function burnFrom(address account, uint256 amount) public {
        _spendAllowance(account, _msgSender(), amount);
        _burn(account, amount);
        emit TokensBurned(account, amount);
    }
    
    // Override required by Solidity for multiple inheritance
    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Pausable)
    {
        super._update(from, to, value);
    }
}
