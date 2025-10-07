# 🎨 Creative Royalties DApp

A decentralized application built on Stacks blockchain that automatically distributes royalties to musicians, authors, and artists when their creative work is sold or resold. Built with Clarity smart contracts for transparent and automated royalty management.

## ✨ Features

- 🎵 **Create Digital Artworks**: Artists can mint their creative works with custom royalty percentages
- 💰 **Automatic Royalty Distribution**: Smart contracts automatically distribute royalties on every sale
- 🔄 **Secondary Market Support**: Royalties are paid even on resales between collectors
- 👥 **Multi-Recipient Royalties**: Split royalties between multiple collaborators
- 🏪 **Built-in Marketplace**: Buy and sell creative works directly through the contract
- 📊 **Sales Tracking**: Complete transaction history for each artwork

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Stacks Wallet](https://www.hiro.so/wallet) for interacting with the contract

### Installation

1. Clone the repository:
```bash
git clone https://github.com/nwachukwua59423/Creative-Royalties-DApp.git
cd Creative-Royalties-DApp
```

2. Install dependencies:
```bash
clarinet integrate
```

3. Run tests:
```bash
clarinet test
```

## 📖 Usage

### For Artists 🎨

#### Create an Artwork
```clarity
(contract-call? .Creative-Royalties create-artwork "My Amazing Song" u1000000 u1000)
```
- `title`: Name of your creative work (max 100 characters)
- `price`: Initial price in microSTX (1 STX = 1,000,000 microSTX)
- `royalty-percentage`: Royalty percentage in basis points (1000 = 10%)

#### Add Collaborators
```clarity
(contract-call? .Creative-Royalties add-royalty-recipient u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u2500)
```
- Split royalties with band members, co-writers, or producers
- Percentage in basis points (2500 = 25%)

### For Collectors 🛒

#### Purchase Artwork
```clarity
(contract-call? .Creative-Royalties purchase-artwork u1)
```

#### Resell Artwork
```clarity
(contract-call? .Creative-Royalties resell-artwork u1 u1500000)
(contract-call? .Creative-Royalties secondary-purchase u1)
```

### Read-Only Functions 📊

#### Get Artwork Details
````clarity
(contract-call? .Creative-Royalties get-artwork-details u1)
