# ValidatorScore

A validator reputation oracle smart contract for the Stacks blockchain that measures uptime, slashing events, and consensus participation with stake-weighted scoring for network security assessment.

## Overview

ValidatorScore provides a comprehensive on-chain reputation system for network validators. The contract tracks multiple performance metrics, computes weighted composite scores, and maintains reputation tiers to help assess validator reliability and trustworthiness.

## Features

- **Multi-Factor Reputation Scoring**: Combines uptime (40%), slashing history (30%), and consensus participation (30%) into a composite score
- **Stake-Weighted Scoring**: Higher stake tiers receive score multipliers (up to 120% for 10,000+ STX)
- **Oracle-Based Reporting**: Authorized oracle operators submit validator metrics
- **Reputation Tiers**: Five-tier system from "At Risk" to "Elite" based on composite scores
- **Slashing Cooldown**: 7-day cooldown between slash reports to prevent abuse
- **Rolling Score History**: Maintains historical score averages for trend analysis
- **Global Network Statistics**: Tracks total validators, total stake, and average network score

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Max Score | 10,000 (100.00%) |
| Min Stake | 1,000,000 microSTX (1 STX) |
| Slashing Cooldown | 1,008 blocks (~7 days) |
| Blocks Per Day | ~144 |

### Scoring Weights

| Metric | Weight |
|--------|--------|
| Uptime | 40% |
| Slashing History | 30% |
| Consensus Participation | 30% |

### Stake Tiers

| Tier | Minimum Stake | Score Multiplier |
|------|---------------|------------------|
| Base | < 100 STX | 100% |
| Tier 1 | 100 STX | 105% |
| Tier 2 | 1,000 STX | 110% |
| Tier 3 | 10,000 STX | 120% |

### Reputation Tiers

| Tier | Name | Minimum Score |
|------|------|---------------|
| 5 | Elite | 9,000 (90%) |
| 4 | Trusted | 7,500 (75%) |
| 3 | Standard | 5,000 (50%) |
| 2 | Probation | 2,500 (25%) |
| 1 | At Risk | 0 (0%) |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- Node.js v16 or higher (for testing)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ValidatorScore.git
cd ValidatorScore
```

2. Install dependencies:
```bash
cd ValidatorScore_contract
npm install
```

3. Verify the contract compiles:
```bash
clarinet check
```

## Usage Examples

### Registering a Validator

```clarity
;; Register a new validator with 100 STX stake
(contract-call? .ValidatorScore register-validator
    'ST1VALIDATOR...
    u100000000)
```

### Reporting Metrics (Oracle Only)

```clarity
;; Report uptime: validator participated in 140 of 144 expected blocks
(contract-call? .ValidatorScore report-uptime
    'ST1VALIDATOR...
    u144
    u140)

;; Report slashing event
(contract-call? .ValidatorScore report-slashing 'ST1VALIDATOR...)

;; Report consensus participation: 95 of 100 rounds
(contract-call? .ValidatorScore report-consensus
    'ST1VALIDATOR...
    u100
    u95)
```

### Computing and Querying Scores

```clarity
;; Compute validator's current score
(contract-call? .ValidatorScore compute-score 'ST1VALIDATOR...)

;; Get validator profile with all data
(contract-call? .ValidatorScore get-validator-profile 'ST1VALIDATOR...)

;; Check if validator is in good standing (score >= 50%)
(contract-call? .ValidatorScore is-good-standing 'ST1VALIDATOR...)

;; Get reputation tier
(contract-call? .ValidatorScore get-reputation-tier 'ST1VALIDATOR...)
```

### Administrative Functions

```clarity
;; Add an oracle operator (owner only)
(contract-call? .ValidatorScore add-oracle 'ST1ORACLE...)

;; Remove an oracle operator (owner only)
(contract-call? .ValidatorScore remove-oracle 'ST1ORACLE...)

;; Transfer ownership (owner only)
(contract-call? .ValidatorScore transfer-ownership 'ST1NEWOWNER...)
```

## Contract Functions

### Administrative Functions

| Function | Access | Description |
|----------|--------|-------------|
| `transfer-ownership` | Owner | Transfer contract ownership to a new principal |
| `add-oracle` | Owner | Authorize a new oracle operator |
| `remove-oracle` | Owner | Revoke oracle authorization |

### Validator Management

| Function | Access | Description |
|----------|--------|-------------|
| `register-validator` | Owner/Oracle | Register a new validator with initial stake |
| `update-stake` | Owner/Oracle | Update a validator's stake amount |
| `deactivate-validator` | Owner/Oracle | Mark a validator as inactive |
| `reactivate-validator` | Owner/Oracle | Reactivate an inactive validator |

### Metrics Reporting

| Function | Access | Description |
|----------|--------|-------------|
| `report-uptime` | Oracle | Submit block participation metrics |
| `report-slashing` | Oracle | Record a slashing event |
| `report-consensus` | Oracle | Submit consensus round participation |

### Score Computation

| Function | Access | Description |
|----------|--------|-------------|
| `compute-score` | Public | Calculate and store validator's composite score |

### Read-Only Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `get-validator` | Validator data | Basic validator info (stake, status, registration) |
| `get-validator-metrics` | Metrics data | Performance metrics (uptime, slashing, consensus) |
| `get-validator-scores` | Score data | Composite and weighted scores |
| `get-validator-profile` | Complete profile | All validator data combined |
| `get-reputation-tier` | Tier info | Current reputation tier based on score |
| `is-good-standing` | Boolean | Check if score >= 50% |
| `get-oracle` | Oracle data | Oracle authorization and statistics |
| `get-global-stats` | Network stats | Total validators, stake, average score |
| `get-owner` | Principal | Current contract owner |
| `get-stake-multiplier` | Multiplier | Calculate stake tier multiplier |
| `get-uptime-percentage` | Percentage | Human-readable uptime rate |
| `get-consensus-rate` | Percentage | Human-readable consensus participation rate |
| `is-authorized-oracle` | Boolean | Check oracle authorization status |

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-VALIDATOR-NOT-FOUND | Validator does not exist |
| u102 | ERR-VALIDATOR-ALREADY-EXISTS | Validator already registered |
| u103 | ERR-INVALID-STAKE | Stake below minimum threshold |
| u104 | ERR-INVALID-SCORE | Invalid score value |
| u105 | ERR-VALIDATOR-INACTIVE | Validator is not active |
| u106 | ERR-INVALID-PARAMS | Invalid function parameters |
| u107 | ERR-COOLDOWN-ACTIVE | Slashing cooldown period active |

## Deployment Guide

### Local Development

1. Start the Clarinet console:
```bash
cd ValidatorScore_contract
clarinet console
```

2. Deploy and test interactively in the REPL.

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Review and generate the deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

## Testing

Run the test suite:
```bash
cd ValidatorScore_contract
npm test
```

Or using Clarinet directly:
```bash
clarinet test
```

## Project Structure

```
ValidatorScore/
├── README.md
├── ValidatorScore_contract/
│   ├── Clarinet.toml           # Clarinet configuration
│   ├── contracts/
│   │   └── ValidatorScore.clar # Main contract
│   ├── settings/               # Network deployment settings
│   ├── tests/                  # Test files
│   ├── package.json
│   ├── tsconfig.json
│   └── vitest.config.js
└── .gitignore
```

## Security Considerations

### Access Control
- Only the contract owner can add/remove oracle operators and transfer ownership
- Only authorized oracles can submit validator metrics
- Validator registration and stake updates require owner or oracle authorization

### Rate Limiting
- Slashing events have a 7-day (1,008 block) cooldown to prevent spam/abuse
- Oracle reports are tracked with block timestamps

### Input Validation
- All stake amounts must meet minimum threshold (1 STX)
- Block/round participation cannot exceed expected totals
- Slashing events are capped at 10 for scoring calculation

### Best Practices
- Regularly audit oracle operator list
- Monitor for unusual reporting patterns
- Consider implementing multi-signature oracle consensus for critical updates
- Review score computations before making high-stakes decisions based on them

### Limitations
- Scores are only as reliable as the oracle data submitted
- Historical score averaging is simplified (two-point moving average)
- No built-in dispute resolution mechanism

## License

This project is provided as-is for educational and development purposes.

## Contributing

Contributions are welcome. Please submit issues and pull requests to the project repository.
