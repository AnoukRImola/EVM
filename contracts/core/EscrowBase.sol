// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "../interfaces/ITetherEscrowStandard.sol";

/**
 * @title EscrowBase
 * @notice Base contract for Trustless Work escrows
 * @dev Contains shared logic for roles, milestones, and flags
 * @dev Implements TES-1 (Tether Escrow Standard v1) for USDT interoperability
 */
abstract contract EscrowBase is ReentrancyGuard, ITetherEscrowStandard {
    // ============ Structs ============

    struct Roles {
        address approver;           // Validates milestone completion
        address serviceProvider;    // Delivers the work
        address platformAddress;    // Platform (fee receiver)
        address releaseSigner;      // Executes fund release
        address disputeResolver;    // Arbitrates conflicts
        address receiver;           // Final destination of funds
    }

    struct Milestone {
        string description;
        bool approved;
    }

    struct Flags {
        bool disputed;
        bool released;
        bool resolved;
    }

    // ============ State Variables ============

    string public engagementId;
    string public title;
    string public description;
    Roles public roles;
    uint256 public amount;          // In USDT (6 decimals!)
    uint256 public platformFee;     // In basis points (e.g., 250 = 2.5%)
    Milestone[] public milestones;
    Flags public flags;
    IERC20 public token;            // USDT token
    address public trustedForwarder; // For gasless transactions

    // ============ Yield Generation (USDT Programmable Vaults) ============
    uint256 public depositTimestamp; // When funds were deposited
    uint256 public constant MOCK_APY = 400; // 4% APY in basis points

    // ============ Events ============

    event EscrowInitialized(
        string indexed engagementId,
        address indexed serviceProvider,
        uint256 amount
    );
    event EscrowFunded(address indexed funder, uint256 amount);
    event MilestoneApproved(uint256 indexed milestoneIndex);
    event FundsReleased(address indexed receiver, uint256 amount);
    event DisputeRaised(address indexed initiator);
    event DisputeResolved(address indexed resolver);
    event YieldGenerated(uint256 yieldAmount, uint256 timeElapsed);

    // TES-1 Standard Events inherited from ITetherEscrowStandard interface

    // ============ Modifiers ============

    modifier onlyRole(address role) {
        require(_msgSender() == role, "EscrowBase: unauthorized");
        _;
    }

    modifier notDisputed() {
        require(!flags.disputed, "EscrowBase: escrow is disputed");
        _;
    }

    modifier notReleased() {
        require(!flags.released, "EscrowBase: already released");
        _;
    }

    // ============ Constructor ============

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
    ) {
        require(_amount > 0, "EscrowBase: amount must be > 0");
        require(_roles.approver != address(0), "EscrowBase: invalid approver");
        require(_roles.serviceProvider != address(0), "EscrowBase: invalid provider");
        require(_roles.receiver != address(0), "EscrowBase: invalid receiver");
        require(_token != address(0), "EscrowBase: invalid token");

        engagementId = _engagementId;
        title = _title;
        description = _description;
        roles = _roles;
        amount = _amount;
        platformFee = _platformFee;
        token = IERC20(_token);
        trustedForwarder = _trustedForwarder;

        // Initialize milestones
        for (uint256 i = 0; i < _milestoneDescriptions.length; i++) {
            milestones.push(
                Milestone({
                    description: _milestoneDescriptions[i],
                    approved: false
                })
            );
        }

        emit EscrowInitialized(_engagementId, _roles.serviceProvider, _amount);
    }

    // ============ Internal Functions ============

    /**
     * @notice Support for EIP-2771 meta-transactions
     */
    function _msgSender() internal view virtual returns (address sender) {
        if (msg.sender == trustedForwarder && msg.data.length >= 20) {
            assembly {
                sender := shr(96, calldataload(sub(calldatasize(), 20)))
            }
        } else {
            sender = msg.sender;
        }
    }

    /**
     * @notice Calculate platform fee amount
     */
    function _calculatePlatformFee(uint256 _amount) internal view returns (uint256) {
        return (_amount * platformFee) / 10000; // Basis points
    }

    // ============ View Functions ============

    function getMilestone(uint256 index) external view returns (Milestone memory) {
        require(index < milestones.length, "EscrowBase: invalid index");
        return milestones[index];
    }

    function getMilestonesCount() external view returns (uint256) {
        return milestones.length;
    }

    function getBalance() external view returns (uint256) {
        return token.balanceOf(address(this));
    }

    function allMilestonesApproved() public view returns (bool) {
        for (uint256 i = 0; i < milestones.length; i++) {
            if (!milestones[i].approved) {
                return false;
            }
        }
        return true;
    }

    /**
     * @notice Calculate accumulated yield on locked USDT
     * @dev Uses MOCK_APY (4%) to calculate simple interest
     * @return yieldAmount The amount of yield generated (in USDT, 6 decimals)
     */
    function getAccumulatedYield() public view returns (uint256) {
        if (depositTimestamp == 0) return 0;

        uint256 timeElapsed = block.timestamp - depositTimestamp;
        uint256 principal = amount;

        // Simple interest calculation: (Principal * APY * Time) / (365 days * 10000)
        // APY is in basis points, so divide by 10000
        return (principal * MOCK_APY * timeElapsed) / (365 days * 10000);
    }

    // ============ TES-1 Standard Implementation ============

    /**
     * @notice Get total USDT locked in this escrow
     * @dev Part of TES-1 standard
     */
    function totalUSDTLocked() external view override returns (uint256) {
        return token.balanceOf(address(this));
    }

    /**
     * @notice Get total yield generated by this escrow
     * @dev Part of TES-1 standard
     */
    function totalYieldGenerated() external view override returns (uint256) {
        return getAccumulatedYield();
    }

    /**
     * @notice Get average hold time for USDT in this escrow
     * @dev Part of TES-1 standard
     */
    function averageHoldTime() external view override returns (uint256) {
        if (depositTimestamp == 0) return 0;
        return block.timestamp - depositTimestamp;
    }

    /**
     * @notice Deposit USDT into escrow
     * @dev Part of TES-1 standard - implemented in child contracts
     */
    function depositUSDT(uint256 _amount) external virtual override;

    /**
     * @notice Release USDT with yield
     * @dev Part of TES-1 standard - implemented in child contracts
     */
    function releaseWithYield() external virtual override;

    /**
     * @notice Get current yield rate (APY)
     * @dev Part of TES-1 standard
     */
    function getYieldRate() external pure override returns (uint256) {
        return MOCK_APY; // 4% APY in basis points
    }

    /**
     * @notice Check if escrow is in dispute
     * @dev Part of TES-1 standard
     */
    function isDisputed() external view override returns (bool) {
        return flags.disputed;
    }

    /**
     * @notice Check if escrow has been released
     * @dev Part of TES-1 standard
     */
    function isReleased() external view override returns (bool) {
        return flags.released;
    }
}
