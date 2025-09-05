# 🎪 Festcoin - Festival Funding Contract

A community-backed cultural events funding platform built on Stacks blockchain using Clarity smart contracts.

## 🌟 Overview

Festcoin enables creators to launch crowdfunding campaigns for cultural festivals and events. Community members can contribute using FEST tokens, and funds are only released when funding goals are met within the specified timeframe.

## ✨ Features

- 🎭 **Create Festivals**: Launch crowdfunding campaigns for cultural events
- 💰 **Community Funding**: Contributors back festivals with FEST tokens  
- 🎯 **Goal-based Release**: Funds only released when targets are met
- 🔄 **Automatic Refunds**: Contributors get refunded if goals aren't reached
- ⏰ **Time-bound Campaigns**: Festivals have deadline constraints
- 📊 **Progress Tracking**: Real-time funding progress monitoring

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
clarinet new festcoin-project
cd festcoin-project
```

Copy the contract code to `contracts/Festcoin.clar`

### Testing

```bash
clarinet console
```

## 📖 Usage

### For Festival Creators

#### 1. Create a Festival
```clarity
(contract-call? .Festcoin create-festival 
  u"Summer Music Festival" 
  u"A 3-day outdoor music celebration" 
  u1000000 
  u1000)
```

#### 2. Claim Funding (after goal reached)
```clarity
(contract-call? .Festcoin claim-funding u1)
```

#### 3. Cancel Festival (if needed)
```clarity
(contract-call? .Festcoin cancel-festival u1)
```

### For Contributors

#### 1. Contribute to Festival
```clarity
(contract-call? .Festcoin contribute-to-festival u1 u50000)
```

#### 2. Request Refund (if goal not met)
```clarity
(contract-call? .Festcoin refund-contribution u1)
```

### For Token Management

#### Mint Tokens (owner only)
```clarity
(contract-call? .Festcoin mint u1000000 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### Transfer Tokens
```clarity
(contract-call? .Festcoin transfer u10000 tx-sender 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG none)
```

## 🔍 Read-Only Functions

### Get Festival Information
```clarity
(contract-call? .Festcoin get-festival u1)
(contract-call? .Festcoin get-festival-progress u1)
(contract-call? .Festcoin is-festival-successful u1)
```

### Check Contribution Status
```clarity
(contract-call? .Festcoin get-contribution u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
(contract-call? .Festcoin can-claim-refund u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Token Information
```clarity
(contract-call? .Festcoin get-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
(contract-call? .Festcoin get-total-supply)
```

## 🏗️ Contract Architecture

### Data Structures

- **festivals**: Stores festival campaign details
- **contributions**: Tracks individual user contributions  
- **user-balances**: Manages token balances

### Key Functions

- `create-festival`: Launch new funding campaign
- `contribute-to-festival`: Back a festival with tokens
- `claim-funding`: Creator claims funds after success
- `refund-contribution`: Get refund if goal not met

## 🛡️ Security Features

- Owner-only minting controls
- Time-based campaign constraints  
- Goal-based fund release
- Automatic refund mechanisms
- Contribution tracking and validation

## 🎯 Use Cases

- 🎵 Music festivals and concerts
- 🎨 Art exhibitions and galleries  
- 🎭 Theater and performance events
- 📚 Literary festivals and book fairs
- 🍷 Food and cultural celebrations

## 🤝 Contributing

1. Fork the repository
2. Create feature branch
3. Make your changes
4. Add tests
5. Submit pull request

## 📄 License

MIT License - see LICENSE file for details

