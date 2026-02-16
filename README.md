# CustodyScore

A Clarity smart contract for the Stacks blockchain that tracks and scores custody agent reputation based on transaction completion rates, dispute resolution fairness, and fund handling security. The contract implements time-locked scoring mechanisms to prevent score manipulation and ensure fair evaluation of agent performance over time.

## Overview

CustodyScore provides a decentralized reputation system for custody agents, enabling transparent tracking of their performance across multiple metrics. The contract calculates composite scores based on weighted performance indicators and enforces time-locked updates to maintain score integrity.

## Features

- **Agent Registration System**: Self-service registration for custody agents with unique principal-based identification
- **Transaction Tracking**: Complete lifecycle management of custody transactions from creation to completion or failure
- **Dispute Resolution**: Built-in dispute mechanism with fairness tracking and owner-mediated resolution
- **Security Incident Reporting**: Record and track security incidents affecting agent reliability
- **Time-Locked Scoring**: Prevents score manipulation with a 144-block (~24 hour) cooldown period between updates
- **Weighted Score Calculation**: Composite scoring algorithm that weighs completion rate (40%), dispute resolution (35%), and security (25%)
- **Score History**: Immutable historical record of all score updates with timestamps and reasons
- **Agent Lifecycle Management**: Ability to activate and deactivate agents based on performance or compliance

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Language**: Clarity
- **Version**: 1.0.0

### Score Calculation

The contract calculates agent scores using a weighted algorithm:

```
Overall Score = (Completion Rate × 40%) + (Dispute Resolution Rate × 35%) + (Security Score × 25%)
```

**Score Ranges**:
- Minimum Score: 0
- Base Score (New Agents): 1,000
- Maximum Score: 10,000

**Score Components**:
1. **Completion Rate**: Percentage of successfully completed transactions (0-10,000 basis points)
2. **Dispute Resolution Rate**: Percentage of disputes resolved fairly (0-10,000 basis points, defaults to 10,000 if no disputes)
3. **Security Score**: Base 10,000 minus 500 points per security incident

### Time-Lock Mechanism

- **Lock Period**: 144 blocks (~24 hours assuming 10-minute blocks)
- **Purpose**: Prevents frequent score updates and manipulation attempts
- **Enforcement**: Automated check before any score recalculation

### Data Structures

**Agent Profile**:
- Registration timestamp
- Transaction counts (total, completed, failed)
- Dispute statistics (total, resolved fairly)
- Security incident count
- Current score and last update timestamp
- Active status

**Transaction Record**:
- Agent and initiator principals
- Amount and timestamps
- Status (pending, completed, failed)
- Dispute flag

**Dispute Record**:
- Associated transaction ID
- Involved parties (agent, complainant)
- Resolution details and fairness assessment
- Timestamps

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- Node.js (v14 or higher)
- Git

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd CustodyScore
```

2. Navigate to the contract directory:
```bash
cd CustodyScore_contract
```

3. Install dependencies:
```bash
npm install
```

4. Run tests:
```bash
npm test
```

## Usage Examples

### Registering as a Custody Agent

```clarity
(contract-call? .CustodyScore register-agent)
```

Returns: `(ok true)` on success, or error if agent already registered

### Creating a Transaction

```clarity
(contract-call? .CustodyScore create-transaction
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; agent principal
  u1000000)                                      ;; amount in micro-STX
```

Returns: Transaction ID on success

### Completing a Transaction

```clarity
(contract-call? .CustodyScore complete-transaction u0)  ;; transaction ID
```

Must be called by either the agent or transaction initiator.

### Creating a Dispute

```clarity
(contract-call? .CustodyScore create-dispute u0)  ;; transaction ID
```

Must be called by the transaction initiator. Returns dispute ID.

### Resolving a Dispute (Owner Only)

```clarity
(contract-call? .CustodyScore resolve-dispute
  u0                              ;; dispute ID
  "Refunded to complainant"       ;; resolution description
  true)                           ;; fair resolution boolean
```

### Updating Agent Score

```clarity
(contract-call? .CustodyScore update-agent-score
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)  ;; agent principal
```

Subject to time-lock restrictions. Returns new score on success.

### Querying Agent Information

```clarity
;; Get full agent profile
(contract-call? .CustodyScore get-agent
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get agent score only
(contract-call? .CustodyScore get-agent-score
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get completion rate
(contract-call? .CustodyScore get-completion-rate
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get dispute resolution rate
(contract-call? .CustodyScore get-dispute-resolution-rate
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Check if score can be updated
(contract-call? .CustodyScore can-update-score
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

## Contract Functions Documentation

### Public Functions

#### Agent Management

**`register-agent`**
- **Access**: Public
- **Description**: Registers tx-sender as a new custody agent
- **Returns**: `(ok true)` or error
- **Errors**: `err-already-exists (u102)` if agent already registered

**`deactivate-agent (agent principal)`**
- **Access**: Contract owner only
- **Description**: Deactivates an agent, preventing new transactions
- **Returns**: `(ok true)` or error
- **Errors**: `err-owner-only (u100)`, `err-not-found (u101)`

**`reactivate-agent (agent principal)`**
- **Access**: Contract owner only
- **Description**: Reactivates a previously deactivated agent
- **Returns**: `(ok true)` or error
- **Errors**: `err-owner-only (u100)`, `err-not-found (u101)`

#### Transaction Management

**`create-transaction (agent principal) (amount uint)`**
- **Access**: Public
- **Description**: Creates a new custody transaction
- **Parameters**:
  - `agent`: Principal of the custody agent
  - `amount`: Transaction amount in micro-units
- **Returns**: Transaction ID
- **Errors**: `err-not-found (u101)`, `err-invalid-value (u103)`, `err-unauthorized (u105)`

**`complete-transaction (tx-id uint)`**
- **Access**: Agent or transaction initiator
- **Description**: Marks a transaction as successfully completed
- **Returns**: `(ok true)` or error
- **Errors**: `err-not-found (u101)`, `err-invalid-value (u103)`, `err-unauthorized (u105)`

**`fail-transaction (tx-id uint)`**
- **Access**: Agent or contract owner
- **Description**: Marks a transaction as failed
- **Returns**: `(ok true)` or error
- **Errors**: `err-not-found (u101)`, `err-invalid-value (u103)`, `err-unauthorized (u105)`

#### Dispute Management

**`create-dispute (tx-id uint)`**
- **Access**: Transaction initiator only
- **Description**: Creates a dispute for a transaction
- **Returns**: Dispute ID
- **Errors**: `err-not-found (u101)`, `err-already-exists (u102)`, `err-unauthorized (u105)`

**`resolve-dispute (dispute-id uint) (resolution string-ascii 50) (fair bool)`**
- **Access**: Contract owner only
- **Description**: Resolves a dispute with outcome assessment
- **Parameters**:
  - `dispute-id`: ID of the dispute
  - `resolution`: Description of resolution (max 50 characters)
  - `fair`: Whether resolution was fair to the agent
- **Returns**: `(ok true)` or error
- **Errors**: `err-owner-only (u100)`, `err-not-found (u101)`, `err-invalid-value (u103)`

#### Security and Scoring

**`report-security-incident (agent principal)`**
- **Access**: Contract owner only
- **Description**: Records a security incident for an agent
- **Returns**: `(ok true)` or error
- **Errors**: `err-owner-only (u100)`, `err-not-found (u101)`

**`update-agent-score (agent principal)`**
- **Access**: Public (subject to time-lock)
- **Description**: Recalculates and updates agent's score
- **Returns**: New score value
- **Errors**: `err-not-found (u101)`, `err-time-locked (u104)`

### Read-Only Functions

**`get-agent (agent principal)`**
- Returns complete agent profile or none

**`get-transaction (tx-id uint)`**
- Returns transaction details or none

**`get-dispute (dispute-id uint)`**
- Returns dispute details or none

**`get-agent-score (agent principal)`**
- Returns current score as uint

**`get-completion-rate (agent principal)`**
- Returns completion rate in basis points (0-10,000)

**`get-dispute-resolution-rate (agent principal)`**
- Returns dispute resolution rate in basis points (0-10,000)

**`get-score-history (agent principal) (timestamp uint)`**
- Returns historical score entry at specific timestamp

**`get-total-agents`**
- Returns total number of registered agents

**`get-total-transactions`**
- Returns total number of transactions created

**`can-update-score (agent principal)`**
- Returns boolean indicating if score update is permitted (time-lock check)

## Deployment Guide

### Local Development Network

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
::deploy_contract CustodyScore
```

3. Interact with the contract using the console

### Testnet Deployment

1. Configure your deployment settings in `Clarinet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Update deployment configuration for mainnet

3. Deploy with appropriate security measures:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

**Important**: Keep your private keys secure and never commit them to version control.

## Security Notes

### Access Control

- **Contract Owner Privileges**: The contract owner (deployer) has elevated permissions:
  - Resolve disputes
  - Report security incidents
  - Deactivate/reactivate agents
  - Fail transactions (in addition to agents)

- **Agent Permissions**: Registered agents can:
  - Complete or fail their own transactions
  - Have their scores updated by anyone (subject to time-lock)

- **User Permissions**: Transaction initiators can:
  - Create transactions with any active agent
  - Complete transactions they initiated
  - Create disputes for their transactions

### Score Integrity

1. **Time-Lock Protection**: The 144-block cooldown prevents rapid score manipulation and ensures scores reflect sustained performance.

2. **Immutable History**: All score updates are recorded in the score-history map, creating an audit trail.

3. **Weighted Algorithm**: The multi-factor scoring system prevents gaming through a single metric.

### Best Practices

1. **Agent Due Diligence**: Verify agent scores and history before initiating high-value transactions

2. **Dispute Process**: Use the dispute mechanism for legitimate concerns; frivolous disputes may be tracked

3. **Regular Score Updates**: Agents should ensure their scores are updated regularly (after the time-lock period) to reflect current performance

4. **Monitor Security Incidents**: Pay attention to agents with multiple security incidents, as each incident significantly impacts their score (-500 points each)

### Known Limitations

1. **Score History Storage**: The score-history map uses agent + timestamp as key; only one entry per agent per block is stored

2. **String Lengths**: Resolution descriptions are limited to 50 ASCII characters; transaction status to 20 characters

3. **No Score Appeals**: Once a dispute is resolved, the outcome is final and cannot be changed

4. **Owner Centralization**: Critical functions like dispute resolution depend on contract owner action

## Error Codes

- `u100` - `err-owner-only`: Function restricted to contract owner
- `u101` - `err-not-found`: Requested entity does not exist
- `u102` - `err-already-exists`: Entity already exists (duplicate registration/dispute)
- `u103` - `err-invalid-value`: Invalid parameter or state for operation
- `u104` - `err-time-locked`: Score update attempted before time-lock expiration
- `u105` - `err-unauthorized`: Caller lacks permission for this operation

## License

This project is provided as-is for use on the Stacks blockchain. Review the license file for specific terms and conditions.

## Contributing

Contributions are welcome. Please ensure:
- All tests pass before submitting pull requests
- Code follows Clarity best practices
- New features include appropriate test coverage
- Documentation is updated to reflect changes

## Support

For issues, questions, or contributions, please open an issue in the repository issue tracker.
