# Privacy-Preserving AI Bounty Judge

A robust, EVM-compatible smart contract system and architecture for **privacy-preserving AI bounty judging**, built for the Ritual AI ecosystem.

## 🌟 Overview

In traditional open bounty contracts, participant submissions are published in plain text on-chain immediately upon submission. This creates a severe fairness problem ("front-running / copying"): later participants can inspect earlier submissions, copy key insights, and submit refined answers to unfairly win the prize.

This project resolves this vulnerability through two complementary architectural tracks:
1. **Required Track (Commit-Reveal Workflow):** A smart contract mechanism ensuring answers remain hidden as cryptographic commitments until the submission phase ends.
2. **Advanced Track (Ritual-Native TEE Encrypted Submissions):** An end-to-end confidential execution architecture leveraging Ritual Trusted Execution Environments (TEEs) to judge encrypted submissions without ever revealing plaintext to the public chain.

---

## 🔄 Bounty Lifecycle (Commit-Reveal Flow)

```
[ 1. Create Bounty ] ---> [ 2. Active Submission ] ---> [ 3. Active Reveal ] ---> [ 4. Batch Judging ] ---> [ 5. Finalize & Pay ]
  Owner locks reward       Participants send         Participants reveal       Ritual AI evaluates       Owner transfers reward
  & sets deadlines         commitment hash           plaintext & salt         all revealed answers      to selected winner
```

### Step-by-Step Lifecycle Walkthrough:
1. **Creation (`createBounty`)**: The bounty owner specifies the title, rubric, submission duration, reveal duration, and deposits the ETH reward.
2. **Commitment Phase (`submitCommitment`)**: During this window, participants submit only a cryptographic commitment hash:
   $$\text{commitment} = \text{keccak256}(\text{abi.encodePacked}(\text{answer}, \text{salt}, \text{msg.sender}, \text{bountyId}))$$
   *Note: Binding `msg.sender` and `bountyId` prevents front-running and front-copying of hashes.*
3. **Reveal Phase (`revealAnswer`)**: Once the submission deadline passes, participants submit their original plaintext `answer` and secret `salt`. The contract verifies the hash matches the stored commitment.
4. **Batch AI Judging (`judgeAll`)**: After the reveal deadline passes, the owner triggers judging. All verified, revealed submissions are batched into a single Ritual AI inference request.
5. **Finalization (`finalizeWinner`)**: The owner inputs the AI-selected winner index, transferring the locked ETH reward directly to the winner.

---

## 📁 Repository Structure

```
├── src/
│   └── PrivacyBountyJudge.sol     # Core Solidity Smart Contract (0.8.20)
├── test/
│   ├── PrivacyBountyJudge.t.sol   # Foundry Test Suite
│   └── test_runner.py             # Standalone Python Verification Runner
├── ARCHITECTURE.md                 # Advanced Track: TEE & Encrypted Submission Design
├── REFLECTION.md                   # 5-8 Sentence Reflection Question Answer
└── README.md                       # Documentation & Setup Guide
```

---

## 🛠️ Installation & Testing

### Running the Python Simulation Test Suite
No external dependencies are required to verify contract state transitions:
```bash
python3 test/test_runner.py
```

### Running with Foundry
If you have Foundry installed:
```bash
forge test -v
```

---

## 🛡️ Security & Contract Rules Enforced
- **Strict Timelocks**: Submissions and reveals are restricted to their exact execution windows.
- **Single Submission Guard**: One commitment per address per bounty.
- **Tamper-Proof Verification**: Hash mismatch immediately reverts invalid reveals.
- **Batch Evaluation**: Prevents gas bloat by grouping submissions into one AI evaluation pass rather than looping LLM calls per answer.
- **Pull/Push Payout Safety**: Direct Ether transfers backed by state guards preventing double payouts.
