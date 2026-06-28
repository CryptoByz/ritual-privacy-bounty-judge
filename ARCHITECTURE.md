# Architecture Note: Commit-Reveal vs. Ritual-Native Encrypted Submissions

This document provides an architecture comparison between standard EVM Commit-Reveal mechanisms and **Ritual-Native Encrypted Submissions executed inside a Trusted Execution Environment (TEE)** for AI Bounty Judging.

---

## ⚖️ Architectural Comparison Matrix

| Dimension | Standard Commit-Reveal (Required Track) | Ritual-Native TEE Submissions (Advanced Track) |
| :--- | :--- | :--- |
| **Privacy Duration** | Hidden only during submission phase; revealed publicly before judging. | Hidden permanently or revealed only after AI evaluation completes. |
| **On-Chain Footprint** | Stores hash commitments, then full plaintext answers during reveal. | Stores only encrypted payload references / IPFS CID & hash commitments. |
| **Gas Costs** | High gas overhead for long plaintext answers on EVM storage. | Extremely low gas overhead (stores fixed 32-byte hashes & URI strings). |
| **User Friction** | Two-step interaction (User must return to reveal answer with salt). | One-step interaction (User encrypts & submits once). |
| **Collusion Risk** | Participants can see competitors' answers during reveal window before judging. | Zero collusion risk; answers remain encrypted until TEE processes them. |

---

## 🛡️ Advanced Track: Ritual-Native TEE Execution Design

In the advanced Ritual-native design, answers never appear in plaintext on the public blockchain prior to judging. Instead, computational privacy is delegated to a Ritual TEE execution node (e.g., automated via Ritual Infernet / Anvil enclave).

### 📐 End-to-End Private Flow Diagram

```
[ Participant ]
       │
       ├─► 1. Encrypt Answer with Ritual TEE Public Key (ECIES / RSA-OAEP)
       ├─► 2. Upload Encrypted Ciphertext to Decentralized Storage (IPFS / Arweave)
       └─► 3. Call Contract `submitEncryptedReference(bountyId, ipfsCID, payloadHash)`
                               │
                               ▼
                    [ EVM Smart Contract ]
                               │ (Stores IPFS CIDs & hashes only)
                               │
                     [ Judging Phase Triggered ]
                               │
                               ▼
                   [ Ritual TEE Node Enclave ]
                               │
       ┌───────────────────────┴────────────────────────┐
       │ Inside Hardware Enclave (Isolated Memory):      │
       │  a. Decrypt inputs using TEE Private Key       │
       │  b. Batch format all plaintext submissions     │
       │  c. Run AI LLM Evaluation Engine               │
       │  d. Generate Output Bundle & Result Proof      │
       └───────────────────────┬────────────────────────┘
                               │
                               ▼
       [ Publish Result Bundle to Off-Chain Storage & On-Chain ]
                               │
       ├─► Contract Storage: `revealedAnswersHash` & `revealedAnswersRef`
       └─► Winner Finalized & Paid
```

---

## 🔍 Detailed Component Specifications

### 1. Plaintext Existence & Access Control
- **Where plaintext exists**: Plaintext answers exist exclusively inside client memory prior to encryption, and inside the enclave memory of the **Ritual TEE Node** during batch execution.
- **Access permissions**: No external entity (including contract owners, validators, or other participants) can read plaintext submissions on-chain or in-flight.

### 2. On-Chain vs. Off-Chain Storage Breakdown
- **On-Chain**: Fixed size state storage containing `bountyId`, `owner`, `reward`, `submissionDeadline`, `revealedAnswersRef` (string string/URI), and `revealedAnswersHash` (`bytes32`).
- **Off-Chain**: Encrypted payloads and final evaluation bundles stored on IPFS or Arweave. This avoids prohibitive EVM SSTORE gas costs for multi-paragraph answers.

### 3. Batch LLM Judging Integration
During `judgeAll()`, the Ritual TEE orchestrator pulls all encrypted references associated with the `bountyId`. The TEE decrypts all submissions simultaneously, constructs a single batch prompt conforming to the evaluation rubric, and queries the LLM in one unified inference session. This guarantees consistent comparative grading without multiple independent API calls.

### 4. Verification and Final Reveal Pattern
Upon completion of judging, the Ritual TEE generates an output payload formatted as:

```json
{
  "winnerIndex": 1,
  "ranking": [
    { "index": 1, "score": 96, "reason": "Superior algorithm efficiency and low latency." },
    { "index": 0, "score": 82, "reason": "Valid approach but higher memory consumption." }
  ],
  "revealedAnswersRef": "ipfs://QmXoypizjW3WknFiJnKLwHCnL72vedxjQkDDP1mXWo6uco",
  "revealedAnswersHash": "0xe3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  "summary": "Submission 1 satisfied all rubric criteria with optimal performance."
}
```

The contract owner invokes `setAdvancedExecutionBundle` to record `revealedAnswersRef` and `revealedAnswersHash` on-chain. Anyone can independently download the IPFS bundle, compute its SHA-256/Keccak-256 hash, and verify that it matches `revealedAnswersHash` stored on the smart contract.
