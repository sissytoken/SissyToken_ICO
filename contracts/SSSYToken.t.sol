// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "forge-std/Test.sol";
import "../contracts/SSSYToken.sol";

contract SSSYTokenTest is Test {
    SSSYToken public token;
    address public owner;
    address public user1;
    address public user2;
    
    uint256 public constant TOTAL_SUPPLY = 2_000_000 * 10**18;
    
    event Transfer(address indexed from, address indexed to, uint256 value);
    event TokensMinted(address indexed to, uint256 amount);
    event TokensBurned(address indexed from, uint256 amount);
    
    function setUp() public {
        owner = address(this);
        user1 = address(0x1);
        user2 = address(0x2);
        
        token = new SSSYToken(owner);
        
        // Mint initial tokens to owner for testing
        token.mint(owner, TOTAL_SUPPLY);
    }
    
    function test_InitialState() public view {
        assertEq(token.name(), "SISSY Token");
        assertEq(token.symbol(), "SSSY");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), TOTAL_SUPPLY);
        assertEq(token.balanceOf(owner), TOTAL_SUPPLY);
        assertEq(token.owner(), owner);
    }
    
    function test_Transfer() public {
        uint256 amount = 1000 * 10**18;
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(owner, user1, amount);
        
        token.transfer(user1, amount);
        
        assertEq(token.balanceOf(user1), amount);
        assertEq(token.balanceOf(owner), TOTAL_SUPPLY - amount);
    }
    
    function test_Approve() public {
        uint256 amount = 500 * 10**18;
        
        token.approve(user1, amount);
        
        assertEq(token.allowance(owner, user1), amount);
    }
    
    function test_TransferFrom() public {
        uint256 amount = 300 * 10**18;
        
        // Approve user1 to spend tokens
        token.approve(user1, amount);
        
        // Transfer from owner to user2 via user1
        vm.prank(user1);
        token.transferFrom(owner, user2, amount);
        
        assertEq(token.balanceOf(user2), amount);
        assertEq(token.allowance(owner, user1), 0);
    }
    
    function test_Burn() public {
        uint256 burnAmount = 1000 * 10**18;
        uint256 initialBalance = token.balanceOf(owner);
        uint256 initialSupply = token.totalSupply();
        
        vm.expectEmit(true, false, false, true);
        emit TokensBurned(owner, burnAmount);
        
        token.burn(burnAmount);
        
        assertEq(token.balanceOf(owner), initialBalance - burnAmount);
        assertEq(token.totalSupply(), initialSupply - burnAmount);
    }
    
    function test_BurnFrom() public {
        uint256 burnAmount = 500 * 10**18;
        
        // Transfer tokens to user1
        token.transfer(user1, 1000 * 10**18);
        
        // User1 approves owner to burn tokens
        vm.prank(user1);
        token.approve(owner, burnAmount);
        
        uint256 initialBalance = token.balanceOf(user1);
        uint256 initialSupply = token.totalSupply();
        
        vm.expectEmit(true, false, false, true);
        emit TokensBurned(user1, burnAmount);
        
        token.burnFrom(user1, burnAmount);
        
        assertEq(token.balanceOf(user1), initialBalance - burnAmount);
        assertEq(token.totalSupply(), initialSupply - burnAmount);
        assertEq(token.allowance(user1, owner), 0);
    }
    
    function test_Pause() public {
        token.pause();
        assertTrue(token.paused());
        
        // Should revert when trying to transfer while paused
        vm.expectRevert();
        token.transfer(user1, 100 * 10**18);
    }
    
    function test_Unpause() public {
        token.pause();
        token.unpause();
        assertFalse(token.paused());
        
        // Should work after unpause
        token.transfer(user1, 100 * 10**18);
        assertEq(token.balanceOf(user1), 100 * 10**18);
    }
    
    function test_OnlyOwnerCanPause() public {
        vm.prank(user1);
        vm.expectRevert();
        token.pause();
    }
    
    function test_OnlyOwnerCanUnpause() public {
        token.pause();
        
        vm.prank(user1);
        vm.expectRevert();
        token.unpause();
    }
    
    function test_TransferOwnership() public {
        address newOwner = address(0x999);
        
        // Transfer ownership
        token.transferOwnership(newOwner);
        
        // Verify ownership transfer
        assertEq(token.owner(), newOwner);
    }
    
    function test_OnlyOwnerCanTransferOwnership() public {
        vm.prank(user1);
        vm.expectRevert();
        token.transferOwnership(user2);
    }
    
    function testFuzz_Transfer(uint256 amount) public {
        amount = bound(amount, 0, TOTAL_SUPPLY);
        
        token.transfer(user1, amount);
        
        assertEq(token.balanceOf(user1), amount);
        assertEq(token.balanceOf(owner), TOTAL_SUPPLY - amount);
    }
    
    function testFuzz_Burn(uint256 amount) public {
        amount = bound(amount, 0, TOTAL_SUPPLY);
        
        uint256 initialSupply = token.totalSupply();
        token.burn(amount);
        
        assertEq(token.totalSupply(), initialSupply - amount);
    }
    
    function test_CapManagement() public {
        uint256 initialCap = token.totalSupplyCap();
        uint256 newCap = 3_000_000 * 10**18; // 3 million tokens
        
        // Increase cap
        token.increaseCap(newCap);
        
        // Verify cap increased
        assertEq(token.totalSupplyCap(), newCap);
        
        // Mint up to new cap
        uint256 mintAmount = newCap - token.totalSupply();
        token.mint(user1, mintAmount);
        
        assertEq(token.totalSupply(), newCap);
        assertEq(token.balanceOf(user1), mintAmount);
    }
    
    function test_OnlyOwnerCanIncreaseCap() public {
        uint256 newCap = 3_000_000 * 10**18;
        
        vm.prank(user1);
        vm.expectRevert();
        token.increaseCap(newCap);
    }
    
    function test_CannotDecreaseCap() public {
        uint256 currentCap = token.totalSupplyCap();
        uint256 lowerCap = currentCap - 1000 * 10**18;
        
        vm.expectRevert("New cap must be greater than current cap");
        token.increaseCap(lowerCap);
    }
    
    function test_MintRespectsCap() public {
        uint256 currentSupply = token.totalSupply();
        uint256 currentCap = token.totalSupplyCap();
        uint256 remainingCap = currentCap - currentSupply;
        
        // Should be able to mint up to cap
        token.mint(user1, remainingCap);
        assertEq(token.totalSupply(), currentCap);
        
        // Should not be able to mint beyond cap
        vm.expectRevert("Exceeds total supply cap");
        token.mint(user1, 1);
    }
    
    function test_OnlyOwnerCanMint() public {
        vm.prank(user1);
        vm.expectRevert();
        token.mint(user2, 1000 * 10**18);
    }
    
    function test_InitialCapValue() public view {
        assertEq(token.totalSupplyCap(), 2_000_000 * 10**18);
    }
}
