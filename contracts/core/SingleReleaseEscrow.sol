// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./EscrowBase.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/**
 * @title SingleReleaseEscrow
 * @notice Single-release escrow: all milestones must be approved for one payout
 * @dev Inherits from EscrowBase for shared escrow logic
 */
contract SingleReleaseEscrow is EscrowBase {
    using SafeERC20 for IERC20;

    constructor(
        string memory _engagementId,
        string memory _title,
        string memory _description,
        Roles memory _roles,
        uint256 _amount,
        uint256 _platformFee,
        string[] memory _milestoneDescriptions,
        address _token,
        address _trustedForwarder
    )
        EscrowBase(
            _engagementId,
            _title,
            _description,
            _roles,
            _amount,
            _platformFee,
            _milestoneDescriptions,
            _token,
            _trustedForwarder
        )
    {}

    /**
     * @notice Fund the escrow with USDT
     * @param _amount Amount to fund (in USDT with 6 decimals)
     */
    function fundEscrow(uint256 _amount) external nonReentrant notDisputed notReleased {
        require(_amount > 0, "SingleRelease: amount must be > 0");
        require(
            token.balanceOf(address(this)) + _amount <= amount,
            "SingleRelease: exceeds escrow amount"
        );

        token.safeTransferFrom(_msgSender(), address(this), _amount);

        // Set deposit timestamp for yield calculation (only on first deposit)
        if (depositTimestamp == 0) {
            depositTimestamp = block.timestamp;
        }

        emit EscrowFunded(_msgSender(), _amount);
    }

    /**
     * @notice Approve a milestone
     * @param milestoneIndex Index of milestone to approve
     */
    function approveMilestone(uint256 milestoneIndex)
        external
        onlyRole(roles.approver)
        notDisputed
        notReleased
    {
        require(milestoneIndex < milestones.length, "SingleRelease: invalid index");
        require(!milestones[milestoneIndex].approved, "SingleRelease: already approved");

        milestones[milestoneIndex].approved = true;

        emit MilestoneApproved(milestoneIndex);
    }

    /**
     * @notice Release funds to receiver once all milestones approved
     * @dev Only releaseSigner can call, all milestones must be approved
     * @dev Includes accumulated yield as bonus for receiver
     */
    function releaseFunds()
        external
        onlyRole(roles.releaseSigner)
        nonReentrant
        notDisputed
        notReleased
    {
        require(allMilestonesApproved(), "SingleRelease: not all milestones approved");
        require(
            token.balanceOf(address(this)) >= amount,
            "SingleRelease: insufficient balance"
        );

        flags.released = true;

        // Calculate yield (4% APY on locked USDT)
        uint256 yieldAmount = getAccumulatedYield();
        uint256 timeElapsed = depositTimestamp > 0 ? block.timestamp - depositTimestamp : 0;

        // Platform fee is calculated on principal only (not on yield)
        uint256 platformFeeAmount = _calculatePlatformFee(amount);
        uint256 receiverAmount = amount - platformFeeAmount + yieldAmount;

        // Transfer to receiver (principal - fee + yield)
        token.safeTransfer(roles.receiver, receiverAmount);

        // Transfer platform fee if applicable
        if (platformFeeAmount > 0 && roles.platformAddress != address(0)) {
            token.safeTransfer(roles.platformAddress, platformFeeAmount);
        }

        // Emit yield event for tracking
        if (yieldAmount > 0) {
            emit YieldGenerated(yieldAmount, timeElapsed);
        }

        emit FundsReleased(roles.receiver, receiverAmount);

        // Emit TES-1 standard event
        emit USDTReleased(amount, roles.receiver, yieldAmount);
    }

    /**
     * @notice Raise a dispute
     * @dev Can be called by approver or serviceProvider
     */
    function raiseDispute()
        external
        notReleased
    {
        address sender = _msgSender();
        require(
            sender == roles.approver || sender == roles.serviceProvider,
            "SingleRelease: unauthorized"
        );
        require(!flags.disputed, "SingleRelease: already disputed");

        flags.disputed = true;

        emit DisputeRaised(sender);

        // Emit TES-1 standard event
        emit USDTDisputed(engagementId, sender);
    }

    /**
     * @notice Resolve dispute and distribute funds
     * @param receiverAmount Amount to send to receiver
     * @param refundAmount Amount to refund to approver
     */
    function resolveDispute(uint256 receiverAmount, uint256 refundAmount)
        external
        onlyRole(roles.disputeResolver)
        nonReentrant
    {
        require(flags.disputed, "SingleRelease: not disputed");
        require(!flags.released, "SingleRelease: already released");

        uint256 balance = token.balanceOf(address(this));
        require(
            receiverAmount + refundAmount <= balance,
            "SingleRelease: exceeds balance"
        );

        flags.resolved = true;
        flags.released = true;

        // Transfer to receiver if any
        if (receiverAmount > 0) {
            token.safeTransfer(roles.receiver, receiverAmount);
        }

        // Refund to approver if any
        if (refundAmount > 0) {
            token.safeTransfer(roles.approver, refundAmount);
        }

        // Platform fee from receiver amount
        uint256 platformFeeAmount = _calculatePlatformFee(receiverAmount);
        if (platformFeeAmount > 0 && roles.platformAddress != address(0)) {
            token.safeTransfer(roles.platformAddress, platformFeeAmount);
        }

        emit DisputeResolved(roles.disputeResolver);
    }

    // ============ TES-1 Standard Implementation ============

    /**
     * @notice Deposit USDT (TES-1 standard)
     * @dev Wraps fundEscrow for TES-1 compatibility
     */
    function depositUSDT(uint256 _amount) external override {
        this.fundEscrow(_amount);
        // Emit TES-1 standard event
        emit USDTLocked(_amount, engagementId, roles.platformAddress);
    }

    /**
     * @notice Release USDT with yield (TES-1 standard)
     * @dev Wraps releaseFunds for TES-1 compatibility
     */
    function releaseWithYield() external override {
        this.releaseFunds();
    }
}
