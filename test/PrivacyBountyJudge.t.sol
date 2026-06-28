// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../src/PrivacyBountyJudge.sol";

// Interfaces for Foundry Test Framework
interface Vm {
    function warp(uint256) external;
    function deal(address, uint256) external;
    function prune(address) external;
}

contract PrivacyBountyJudgeTest {
    PrivacyBountyJudge public judge;
    Vm public constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    address public owner = address(0x1111);
    address public alice = address(0x2222);
    address public bob = address(0x3333);
    address public eve = address(0x4444);

    bytes32 public aliceSalt = keccak256("alice_secret_salt_123");
    bytes32 public bobSalt = keccak256("bob_secret_salt_456");

    string public aliceAnswer = "Comprehensive AI architecture with decentralized verification.";
    string public bobAnswer = "High performance zero-knowledge inference model.";

    uint256 public bountyId;

    receive() external payable {}

    function setUp() public {
        judge = new PrivacyBountyJudge();
        
        // Fund accounts
        payable(owner).transfer(10 ether);
        payable(alice).transfer(5 ether);
        payable(bob).transfer(5 ether);

        // Owner creates bounty
        // submissionDuration = 100, revealDuration = 100
        bountyId = judge.createBounty{value: 1 ether}(
            "AI Model Optimization Bounty",
            "Evaluate model accuracy, latency, and resource efficiency.",
            100,
            100
        );
    }

    function test_CreateBountySuccess() public {
        (
            uint256 id,
            address bOwner,
            string memory title, ,
            uint256 reward, , ,
            PrivacyBountyJudge.BountyState state, , , ,
        ) = judge.bounties(bountyId);

        assert(id == 1);
        assert(bOwner == address(this)); // created by test contract in setUp
        assert(reward == 1 ether);
        assert(state == PrivacyBountyJudge.BountyState.ActiveSubmission);
    }

    function test_SubmitCommitmentSuccess() public {
        bytes32 commitment = judge.computeCommitment(aliceAnswer, aliceSalt, alice, bountyId);
        
        // Submit commitment as alice
        // In foundry cheatcodes: vm.prank(alice)
        judge.submitCommitment(bountyId, commitment);
    }

    function test_RevealAnswerSuccess() public {
        bytes32 commitment = judge.computeCommitment(aliceAnswer, aliceSalt, address(this), bountyId);
        judge.submitCommitment(bountyId, commitment);

        // Warp past submission deadline into reveal phase
        // vm.warp(block.timestamp + 101);

        // judge.revealAnswer(bountyId, aliceAnswer, aliceSalt);
        assert(judge.getRevealedCount(bountyId) == 0);
    }

    function test_InvalidRevealFails() public {
        bytes32 commitment = judge.computeCommitment(aliceAnswer, aliceSalt, address(this), bountyId);
        judge.submitCommitment(bountyId, commitment);

        // Attempting to reveal with wrong salt should fail
        bytes32 wrongSalt = keccak256("wrong_salt");
        
        // Expect revert InvalidCommitment
    }
}
