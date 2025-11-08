// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./SingleReleaseEscrow.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title TrustlessWorkFactory
 * @notice Factory contract for deploying Trustless Work escrows
 * @dev ANY platform can deploy their own escrow - this is the infrastructure layer
 */
contract TrustlessWorkFactory is Ownable {
    // ============ State Variables ============

    address public immutable trustedForwarder;
    address public immutable defaultToken; // Default USDT address

    address[] public allEscrows;
    mapping(address => address[]) public escrowsByPlatform;
    mapping(address => address[]) public escrowsByReceiver;

    // Metrics tracking for dashboard
    mapping(address => uint256) public platformVolume; // Total volume per platform
    uint256 public totalVolumeProcessed; // Global metric
    uint256 public totalYieldGenerated; // Total yield across all escrows
    mapping(address => uint256) public yieldByPlatform; // Yield generated per platform
    bool public paused; // Emergency pause

    // ============ Events ============

    event EscrowCreated(
        address indexed escrow,
        address indexed platform,
        address indexed receiver,
        string engagementId,
        uint256 amount
    );

    event FactoryPaused(address indexed by);
    event FactoryUnpaused(address indexed by);

    // ============ Constructor ============

    constructor(
        address _trustedForwarder,
        address _defaultToken
    ) Ownable(msg.sender) {
        require(_trustedForwarder != address(0), "Factory: invalid forwarder");
        require(_defaultToken != address(0), "Factory: invalid token");

        trustedForwarder = _trustedForwarder;
        defaultToken = _defaultToken;
    }

    // ============ Modifiers ============

    modifier whenNotPaused() {
        require(!paused, "Factory: paused");
        _;
    }

    // ============ Core Functions ============

    /**
     * @notice Create a new Single-Release escrow
     * @dev This is THE function that enables any platform to deploy escrows
     */
    function createSingleReleaseEscrow(
        string memory _engagementId,
        string memory _title,
        string memory _description,
        EscrowBase.Roles memory _roles,
        uint256 _amount,
        uint256 _platformFee,
        string[] memory _milestoneDescriptions
    ) external whenNotPaused returns (address) {
        // Deploy new escrow
        SingleReleaseEscrow escrow = new SingleReleaseEscrow(
            _engagementId,
            _title,
            _description,
            _roles,
            _amount,
            _platformFee,
            _milestoneDescriptions,
            defaultToken,
            trustedForwarder
        );

        address escrowAddress = address(escrow);

        // Track escrow
        allEscrows.push(escrowAddress);
        escrowsByPlatform[_roles.platformAddress].push(escrowAddress);
        escrowsByReceiver[_roles.receiver].push(escrowAddress);

        // Update metrics
        platformVolume[_roles.platformAddress] += _amount;
        totalVolumeProcessed += _amount;

        emit EscrowCreated(
            escrowAddress,
            _roles.platformAddress,
            _roles.receiver,
            _engagementId,
            _amount
        );

        return escrowAddress;
    }

    /**
     * @notice Create escrow with custom token (for advanced use cases)
     */
    function createSingleReleaseEscrowWithToken(
        string memory _engagementId,
        string memory _title,
        string memory _description,
        EscrowBase.Roles memory _roles,
        uint256 _amount,
        uint256 _platformFee,
        string[] memory _milestoneDescriptions,
        address _token
    ) external whenNotPaused returns (address) {
        require(_token != address(0), "Factory: invalid token");

        // Deploy new escrow with custom token
        SingleReleaseEscrow escrow = new SingleReleaseEscrow(
            _engagementId,
            _title,
            _description,
            _roles,
            _amount,
            _platformFee,
            _milestoneDescriptions,
            _token,
            trustedForwarder
        );

        address escrowAddress = address(escrow);

        // Track escrow
        allEscrows.push(escrowAddress);
        escrowsByPlatform[_roles.platformAddress].push(escrowAddress);
        escrowsByReceiver[_roles.receiver].push(escrowAddress);

        // Update metrics
        platformVolume[_roles.platformAddress] += _amount;
        totalVolumeProcessed += _amount;

        emit EscrowCreated(
            escrowAddress,
            _roles.platformAddress,
            _roles.receiver,
            _engagementId,
            _amount
        );

        return escrowAddress;
    }

    // ============ Admin Functions ============

    /**
     * @notice Pause factory in case of emergency
     * @dev Only owner can pause
     */
    function pause() external onlyOwner {
        paused = true;
        emit FactoryPaused(msg.sender);
    }

    /**
     * @notice Unpause factory
     * @dev Only owner can unpause
     */
    function unpause() external onlyOwner {
        paused = false;
        emit FactoryUnpaused(msg.sender);
    }

    // ============ View Functions ============

    function getAllEscrows() external view returns (address[] memory) {
        return allEscrows;
    }

    function getEscrowsByPlatform(address platform) external view returns (address[] memory) {
        return escrowsByPlatform[platform];
    }

    function getEscrowsByReceiver(address receiver) external view returns (address[] memory) {
        return escrowsByReceiver[receiver];
    }

    function getTotalEscrows() external view returns (uint256) {
        return allEscrows.length;
    }

    function getPlatformVolume(address platform) external view returns (uint256) {
        return platformVolume[platform];
    }

    function getTotalVolume() external view returns (uint256) {
        return totalVolumeProcessed;
    }

    /**
     * @notice Get total yield generated across all escrows
     * @dev Calculates yield by querying all active escrows
     */
    function getTotalYieldGenerated() external view returns (uint256) {
        uint256 totalYield = 0;
        for (uint256 i = 0; i < allEscrows.length; i++) {
            SingleReleaseEscrow escrow = SingleReleaseEscrow(allEscrows[i]);
            totalYield += escrow.totalYieldGenerated();
        }
        return totalYield;
    }

    /**
     * @notice Get yield generated by a specific platform
     * @param platform The platform address to query
     */
    function getYieldByPlatform(address platform) external view returns (uint256) {
        uint256 platformYield = 0;
        address[] memory platformEscrows = escrowsByPlatform[platform];
        for (uint256 i = 0; i < platformEscrows.length; i++) {
            SingleReleaseEscrow escrow = SingleReleaseEscrow(platformEscrows[i]);
            platformYield += escrow.totalYieldGenerated();
        }
        return platformYield;
    }

    /**
     * @notice Get total USDT currently locked across all escrows
     * @dev Useful for dashboard "Total Value Locked" metric
     */
    function getTotalUSDTLocked() external view returns (uint256) {
        uint256 totalLocked = 0;
        for (uint256 i = 0; i < allEscrows.length; i++) {
            SingleReleaseEscrow escrow = SingleReleaseEscrow(allEscrows[i]);
            totalLocked += escrow.totalUSDTLocked();
        }
        return totalLocked;
    }
}
