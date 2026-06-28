// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title PrivacyBountyJudge
 * @notice Privacy-Preserving AI Bounty Judge with Commit-Reveal & Ritual TEE Integration support.
 * @dev Implements commit-reveal workflow for competitive fairness and batch AI judging.
 */
contract PrivacyBountyJudge {
    
    // --- Custom Errors ---
    error InvalidDuration();
    error RewardRequired();
    error BountyNotFound();
    error SubmissionPhaseEnded();
    error SubmissionPhaseActive();
    error RevealPhaseEnded();
    error RevealPhaseActive();
    error AlreadyCommitted();
    error NoCommitmentFound();
    error AlreadyRevealed();
    error InvalidCommitment();
    error Unauthorized();
    error AlreadyJudged();
    error JudgingNotComplete();
    error InvalidWinnerIndex();
    error BountyFinalized();
    error TransferFailed();

    // --- Enums & Structs ---
    enum BountyState { ActiveSubmission, ActiveReveal, AwaitingJudging, Judged, Finalized }

    struct Bounty {
        uint256 id;
        address owner;
        string title;
        string rubric;
        uint256 reward;
        uint256 submissionDeadline;
        uint256 revealDeadline;
        BountyState state;
        uint256 winnerIndex;
        address winnerAddress;
        // Advanced Track TEE / Bundle references
        string revealedAnswersRef;
        bytes32 revealedAnswersHash;
    }

    struct Commitment {
        bytes32 hash;
        bool exists;
    }

    struct RevealedSubmission {
        address participant;
        string answer;
        uint256 timestamp;
    }

    // --- State Variables ---
    uint256 public nextBountyId;
    mapping(uint256 => Bounty) public bounties;
    
    // bountyId => participant address => Commitment
    mapping(uint256 => mapping(address => Commitment)) public commitments;
    
    // bountyId => participant address => revealed index + 1 (0 means not revealed)
    mapping(uint256 => mapping(address => uint256)) public revealedIndices;
    
    // bountyId => list of revealed submissions for batch judging
    mapping(uint256 => RevealedSubmission[]) public revealedSubmissions;

    // --- Events ---
    event BountyCreated(uint256 indexed bountyId, address indexed owner, string title, uint256 reward, uint256 submissionDeadline, uint256 revealDeadline);
    event CommitmentSubmitted(uint256 indexed bountyId, address indexed participant, bytes32 commitment);
    event AnswerRevealed(uint256 indexed bountyId, address indexed participant, string answer);
    event BatchJudgingRequested(uint256 indexed bountyId, uint256 revealedCount, bytes llmInput);
    event WinnerFinalized(uint256 indexed bountyId, address indexed winner, uint256 reward);
    event AdvancedBundleSet(uint256 indexed bountyId, string bundleRef, bytes32 bundleHash);

    // --- Modifiers ---
    modifier onlyBountyOwner(uint256 bountyId) {
        if (bounties[bountyId].owner != msg.sender) revert Unauthorized();
        _;
    }

    modifier bountyExists(uint256 bountyId) {
        if (bounties[bountyId].owner == address(0)) revert BountyNotFound();
        _;
    }

    // --- Helper Pure Functions ---
    /**
     * @notice Helper to calculate commitment hash off-chain or on-chain
     */
    function computeCommitment(
        string calldata answer,
        bytes32 salt,
        address sender,
        uint256 bountyId
    ) public pure returns (bytes32) {
        return keccak256(abi.encodePacked(answer, salt, sender, bountyId));
    }

    // --- Core Functions ---

    /**
     * @notice Creates a new bounty with specified deadlines and ETH reward
     */
    function createBounty(
        string calldata title,
        string calldata rubric,
        uint256 submissionDuration,
        uint256 revealDuration
    ) external payable returns (uint256) {
        if (msg.value == 0) revert RewardRequired();
        if (submissionDuration == 0 || revealDuration == 0) revert InvalidDuration();

        uint256 bountyId = ++nextBountyId;
        uint256 subDeadline = block.timestamp + submissionDuration;
        uint256 revDeadline = subDeadline + revealDuration;

        bounties[bountyId] = Bounty({
            id: bountyId,
            owner: msg.sender,
            title: title,
            rubric: rubric,
            reward: msg.value,
            submissionDeadline: subDeadline,
            revealDeadline: revDeadline,
            state: BountyState.ActiveSubmission,
            winnerIndex: 0,
            winnerAddress: address(0),
            revealedAnswersRef: "",
            revealedAnswersHash: bytes32(0)
        });

        emit BountyCreated(bountyId, msg.sender, title, msg.value, subDeadline, revDeadline);
        return bountyId;
    }

    /**
     * @notice 1. Submit Commitment phase (Required Track)
     */
    function submitCommitment(uint256 bountyId, bytes32 commitment) external bountyExists(bountyId) {
        Bounty storage bounty = bounties[bountyId];
        if (block.timestamp >= bounty.submissionDeadline) revert SubmissionPhaseEnded();
        if (commitments[bountyId][msg.sender].exists) revert AlreadyCommitted();

        commitments[bountyId][msg.sender] = Commitment({
            hash: commitment,
            exists: true
        });

        emit CommitmentSubmitted(bountyId, msg.sender, commitment);
    }

    /**
     * @notice 2. Reveal Answer phase (Required Track)
     */
    function revealAnswer(
        uint256 bountyId,
        string calldata answer,
        bytes32 salt
    ) external bountyExists(bountyId) {
        Bounty storage bounty = bounties[bountyId];
        if (block.timestamp < bounty.submissionDeadline) revert SubmissionPhaseActive();
        if (block.timestamp >= bounty.revealDeadline) revert RevealPhaseEnded();
        
        Commitment memory userCommitment = commitments[bountyId][msg.sender];
        if (!userCommitment.exists) revert NoCommitmentFound();
        if (revealedIndices[bountyId][msg.sender] != 0) revert AlreadyRevealed();

        // Verify hash
        bytes32 expectedHash = computeCommitment(answer, salt, msg.sender, bountyId);
        if (expectedHash != userCommitment.hash) revert InvalidCommitment();

        // Store revealed submission
        revealedSubmissions[bountyId].push(RevealedSubmission({
            participant: msg.sender,
            answer: answer,
            timestamp: block.timestamp
        }));

        revealedIndices[bountyId][msg.sender] = revealedSubmissions[bountyId].length;

        emit AnswerRevealed(bountyId, msg.sender, answer);
    }

    /**
     * @notice 3. Batch Judging Trigger (Required Track / Ritual Integration)
     */
    function judgeAll(uint256 bountyId, bytes calldata llmInput) external bountyExists(bountyId) onlyBountyOwner(bountyId) {
        Bounty storage bounty = bounties[bountyId];
        if (block.timestamp < bounty.revealDeadline) revert RevealPhaseActive();
        if (bounty.state == BountyState.Judged || bounty.state == BountyState.Finalized) revert AlreadyJudged();

        bounty.state = BountyState.Judged;

        emit BatchJudgingRequested(bountyId, revealedSubmissions[bountyId].length, llmInput);
    }

    /**
     * @notice 4. Finalize Winner & Pay Reward (Required Track)
     */
    function finalizeWinner(uint256 bountyId, uint256 winnerIndex) external bountyExists(bountyId) onlyBountyOwner(bountyId) {
        Bounty storage bounty = bounties[bountyId];
        if (bounty.state != BountyState.Judged) revert JudgingNotComplete();
        
        uint256 totalRevealed = revealedSubmissions[bountyId].length;
        if (totalRevealed == 0 || winnerIndex >= totalRevealed) revert InvalidWinnerIndex();

        bounty.state = BountyState.Finalized;
        bounty.winnerIndex = winnerIndex;
        
        address winner = revealedSubmissions[bountyId][winnerIndex].participant;
        bounty.winnerAddress = winner;
        uint256 rewardAmount = bounty.reward;

        (bool success, ) = payable(winner).call{value: rewardAmount}("");
        if (!success) revert TransferFailed();

        emit WinnerFinalized(bountyId, winner, rewardAmount);
    }

    // --- Advanced Track Functions ---

    /**
     * @notice Set off-chain bundle reference & hash for TEE / Advanced encrypted submission tracking
     */
    function setAdvancedExecutionBundle(
        uint256 bountyId,
        string calldata bundleRef,
        bytes32 bundleHash
    ) external bountyExists(bountyId) onlyBountyOwner(bountyId) {
        Bounty storage bounty = bounties[bountyId];
        bounty.revealedAnswersRef = bundleRef;
        bounty.revealedAnswersHash = bundleHash;

        emit AdvancedBundleSet(bountyId, bundleRef, bundleHash);
    }

    // --- View Functions ---

    function getRevealedSubmissions(uint256 bountyId) external view returns (RevealedSubmission[] memory) {
        return revealedSubmissions[bountyId];
    }

    function getRevealedCount(uint256 bountyId) external view returns (uint256) {
        return revealedSubmissions[bountyId].length;
    }
}
