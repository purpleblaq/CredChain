# CredChain

Blockchain credential validation protocol for skill certification and professional competency recognition through staked validator networks and reputation scoring.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

CredChain is a decentralized credential validation system built on the Stacks blockchain using Clarity smart contracts. The protocol enables organizations to issue verifiable skill certifications while leveraging a network of staked validators to ensure credential authenticity through consensus-based verification.

The system introduces economic incentives through a native CRED token that validators must stake to participate, creating accountability and alignment of interests across the network.

## Features

### Credential Management
- **Credential Issuance**: Authorized issuers can create credentials for skill certifications with customizable categories, skill levels (1-5 scale), and validity periods
- **Metadata Support**: Off-chain metadata storage via IPFS hash references for extended credential information
- **Expiration Handling**: Built-in expiration tracking with automatic validity checks
- **Revocation Capability**: Issuers and administrators can revoke credentials when necessary

### Validator Network
- **Staked Validation**: Validators must stake a minimum of 1,000,000 CRED tokens to participate
- **Reputation System**: Dynamic reputation scoring (0-10,000) based on validation accuracy
- **Consensus Mechanism**: Credentials require a minimum of 3 validator approvals to achieve validated status
- **Cooldown Period**: 144-block cooldown (~24 hours) for unstaking to prevent flash attacks

### Token Economics
- **Native CRED Token**: Fungible token for staking and reward distribution
- **Validation Rewards**: Validators earn 1,000 CRED tokens per validation performed
- **Reputation-Weighted Voting**: Validator influence scaled by reputation score

### Administrative Controls
- **Issuer Authorization**: Only approved issuers can create credentials
- **Contract Pause Mechanism**: Emergency pause functionality for security incidents
- **Owner Privileges**: Secure administrative functions for contract management

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Token Standard | SIP-010 Fungible Token |
| Minimum Validator Stake | 1,000,000 CRED |
| Validation Threshold | 3 approvals |
| Maximum Reputation | 10,000 |
| Initial Validator Reputation | 1,000 |
| Validation Reward | 1,000 CRED |
| Unstake Cooldown | 144 blocks (~24 hours) |
| Reputation Decay Rate | 5% per period |
| Skill Level Range | 1-5 |

### Credential Status Codes

| Status | Code | Description |
|--------|------|-------------|
| PENDING | 0 | Awaiting validator consensus |
| VALIDATED | 1 | Approved by validator network |
| REJECTED | 2 | Rejected by validator consensus |
| REVOKED | 3 | Revoked by issuer or admin |

### Error Codes

| Error | Code | Description |
|-------|------|-------------|
| ERR-NOT-AUTHORIZED | u100 | Caller lacks required permissions |
| ERR-ALREADY-EXISTS | u101 | Entity already registered |
| ERR-NOT-FOUND | u102 | Requested entity not found |
| ERR-INSUFFICIENT-STAKE | u103 | Stake amount below minimum |
| ERR-INVALID-STATUS | u104 | Invalid status for operation |
| ERR-ALREADY-VALIDATED | u105 | Validator already voted |
| ERR-SELF-VALIDATION | u106 | Cannot validate own credential |
| ERR-CREDENTIAL-EXPIRED | u107 | Credential past expiration |
| ERR-INSUFFICIENT-BALANCE | u108 | Insufficient token balance |
| ERR-INVALID-AMOUNT | u109 | Invalid amount specified |
| ERR-COOLDOWN-ACTIVE | u110 | Unstake cooldown in progress |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16.0.0 or higher
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/CredChain.git
cd CredChain
```

2. Install dependencies:
```bash
cd CredChain_contract
npm install
```

3. Verify installation:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

### Project Structure

```
CredChain/
├── CredChain_contract/
│   ├── contracts/
│   │   └── CredChain.clar      # Main smart contract
│   ├── tests/                   # Test files
│   ├── settings/                # Deployment configurations
│   ├── Clarinet.toml           # Clarinet configuration
│   ├── package.json            # Node dependencies
│   └── vitest.config.js        # Test configuration
├── .gitignore
└── README.md
```

## Usage Examples

### Using Clarinet Console

Launch the Clarinet console for interactive testing:

```bash
cd CredChain_contract
clarinet console
```

### Authorize an Issuer (Admin)

```clarity
(contract-call? .CredChain authorize-issuer 'ST1ISSUER... "Technology,Engineering")
```

### Register as a Validator

```clarity
;; First, ensure you have tokens
(contract-call? .CredChain mint-initial-supply tx-sender u2000000)

;; Register with minimum stake
(contract-call? .CredChain register-validator u1000000)
```

### Issue a Credential

```clarity
(contract-call? .CredChain issue-credential
    'ST1HOLDER...                              ;; holder principal
    "Software Engineering"                     ;; skill category
    "Smart Contract Development"               ;; skill name
    u4                                         ;; skill level (1-5)
    u52560                                     ;; validity period in blocks (~1 year)
    0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef  ;; metadata hash
)
```

### Validate a Credential

```clarity
;; Approve credential
(contract-call? .CredChain validate-credential u1 true)

;; Reject credential
(contract-call? .CredChain validate-credential u1 false)
```

### Check Credential Validity

```clarity
(contract-call? .CredChain is-credential-valid u1)
```

### Query Validator Information

```clarity
(contract-call? .CredChain get-validator 'ST1VALIDATOR...)
(contract-call? .CredChain get-validator-reputation 'ST1VALIDATOR...)
(contract-call? .CredChain get-validator-accuracy 'ST1VALIDATOR...)
```

### Unstaking Process

```clarity
;; Step 1: Request unstake (starts cooldown)
(contract-call? .CredChain request-unstake)

;; Step 2: After 144 blocks, complete unstake
(contract-call? .CredChain complete-unstake)
```

## Contract Functions

### Administrative Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-contract-paused` | `(paused bool)` | Pause or unpause the contract |
| `authorize-issuer` | `(issuer principal) (specializations string-ascii)` | Authorize a new credential issuer |
| `revoke-issuer` | `(issuer principal)` | Revoke issuer authorization |
| `mint-initial-supply` | `(recipient principal) (amount uint)` | Mint initial token supply |

### Validator Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-validator` | `(stake-amount uint)` | Register as validator with stake |
| `add-stake` | `(amount uint)` | Add tokens to existing stake |
| `request-unstake` | - | Initiate unstaking cooldown |
| `complete-unstake` | - | Withdraw stake after cooldown |

### Credential Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `issue-credential` | `(holder principal) (skill-category string-ascii) (skill-name string-ascii) (skill-level uint) (validity-period uint) (metadata-hash buff)` | Issue new credential |
| `validate-credential` | `(credential-id uint) (approve bool)` | Vote on credential validity |
| `revoke-credential` | `(credential-id uint)` | Revoke an existing credential |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-credential` | `(credential-id uint)` | Credential details or none |
| `get-validator` | `(validator principal)` | Validator details or none |
| `is-active-validator` | `(validator principal)` | Boolean |
| `get-issuer` | `(issuer principal)` | Issuer details or none |
| `is-authorized-issuer` | `(issuer principal)` | Boolean |
| `get-validation` | `(credential-id uint) (validator principal)` | Validation record or none |
| `is-credential-valid` | `(credential-id uint)` | Boolean |
| `get-holder-credential-count` | `(holder principal)` | Count of credentials |
| `get-validator-reputation` | `(validator principal)` | Reputation score |
| `get-validator-accuracy` | `(validator principal)` | Accuracy percentage |
| `get-total-validators` | - | Total validator count |
| `get-total-credentials` | - | Total credential count |
| `get-balance` | `(account principal)` | CRED token balance |
| `get-total-supply` | - | Total CRED supply |
| `is-paused` | - | Contract pause status |
| `get-min-validator-stake` | - | Minimum stake requirement |
| `get-validation-threshold` | - | Required validation count |

## Deployment Guide

### Testnet Deployment

1. Configure deployment settings in `settings/Devnet.toml` or `settings/Testnet.toml`

2. Deploy to testnet:
```bash
cd CredChain_contract
clarinet deployments apply --testnet
```

3. Verify deployment:
```bash
clarinet deployments check --testnet
```

### Mainnet Deployment

1. Update `settings/Mainnet.toml` with production configuration

2. Review and audit the contract thoroughly before mainnet deployment

3. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Mint initial token supply:
```clarity
(contract-call? .CredChain mint-initial-supply 'ST1TREASURY... u1000000000000)
```

2. Authorize initial issuers:
```clarity
(contract-call? .CredChain authorize-issuer 'ST1ISSUER... "Category1,Category2")
```

3. Distribute tokens to initial validators

## Security Notes

### Access Control
- Only the contract owner (deployer) can authorize/revoke issuers, mint tokens, and pause the contract
- Validators cannot validate their own credentials or credentials they issued
- Each validator can only vote once per credential

### Economic Security
- Minimum stake requirement (1M tokens) provides economic disincentive against malicious behavior
- 144-block unstaking cooldown prevents flash loan attacks
- Reputation system penalizes inaccurate validations with score reduction

### Validation Integrity
- Credentials require consensus from multiple validators (default: 3)
- Expired credentials cannot be validated
- Revoked credentials cannot be restored to validated status

### Best Practices
- Always verify issuer authorization before trusting credentials
- Monitor validator reputation scores when evaluating credential validity
- Use `is-credential-valid` for real-time validity checks including expiration
- Implement off-chain monitoring for contract pause events

### Known Limitations
- Reputation decay is not automatically applied; requires periodic manual updates
- No built-in mechanism for validator slashing beyond reputation reduction
- Metadata stored off-chain; ensure IPFS pinning for persistence

### Audit Recommendations
- Conduct thorough security audit before mainnet deployment
- Review token economics and stake requirements for your use case
- Test all edge cases including expired credentials and inactive validators
- Verify access control patterns match organizational requirements

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue on the project repository.
