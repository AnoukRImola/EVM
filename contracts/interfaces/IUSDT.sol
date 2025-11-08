// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title IUSDT
 * @notice Interface for USDT token (non-standard ERC20)
 * @dev USDT doesn't return bool on transfer/approve on some chains
 */
interface IUSDT is IERC20 {
    function decimals() external view returns (uint8);
}
