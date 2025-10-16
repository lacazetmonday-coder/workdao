
## Overview

WorkDAO is a decentralized autonomous organization (DAO) built on the Stacks blockchain using Clarity smart contracts. This system provides democratic governance and management of co-working spaces, allowing community members to collectively manage shared office environments through transparent, blockchain-based decision making.

## System Architecture

The WorkDAO system consists of two main smart contracts:

### 1. Work-DAO Contract (`work-dao.clar`)
- Member registration and management
- Proposal creation and lifecycle management
- Democratic voting mechanisms
- Vote counting and result determination
- Treasury management and membership fees

### 2. Space Management Contract (`space-management.clar`)
- Co-working space inventory management
- Booking and reservation system
- Space availability tracking
- Usage analytics and optimization
- Resource allocation and scheduling

## Key Features

### Community-Managed Spaces
- **Democratic Governance**: All major space decisions made through transparent voting
- **Member-Driven Policies**: Community creates rules for space usage and management
- **Transparent Operations**: All decisions and finances recorded on blockchain
- **Collective Ownership**: Shared responsibility and benefits among all members

### Smart Space Booking
- **Automated Reservations**: Smart contract-based booking system
- **Fair Allocation**: Equitable access to popular spaces and time slots
- **Real-time Availability**: Live updates on space availability and bookings
- **Conflict Resolution**: Automated handling of booking disputes and overlaps

### Flexible Membership Tiers
- **Basic Membership**: Standard voting rights and booking access
- **Premium Membership**: Priority booking and enhanced amenities access
- **Founding Members**: Special voting weight and governance privileges
- **Visitor Passes**: Temporary access for non-members

## Smart Contract Functions

### Work-DAO Contract
- `register-member`: Register new DAO members with membership tier
- `create-proposal`: Submit governance proposals for space management
- `cast-vote`: Vote on active proposals with weighted voting power
- `execute-proposal`: Execute approved proposals automatically
- `get-proposal-details`: Retrieve detailed proposal information
- `get-voting-results`: View current and historical voting outcomes
- `update-member-tier`: Upgrade or modify member status
- `collect-membership-fees`: Handle membership fee payments

### Space Management Contract
- `register-space`: Add new spaces to the co-working inventory
- `book-space`: Reserve desks, meeting rooms, or other areas
- `cancel-booking`: Cancel existing reservations with appropriate notice
- `check-availability`: View real-time space availability
- `get-booking-history`: Retrieve member's booking records
- `update-space-status`: Modify space availability and characteristics
- `get-usage-analytics`: Access space utilization statistics

## Data Structures

### Member Record
```clarity
{
  member-id: uint,
  wallet-address: principal,
  name: (string-ascii 50),
  membership-date: uint,
  membership-tier: (string-ascii 20),
  voting-power: uint,
  is-active: bool,
  total-bookings: uint,
  membership-fees-paid: uint
}
```

### Proposal Structure
```clarity
{
  proposal-id: uint,
  title: (string-ascii 100),
  description: (string-ascii 500),
  proposer: principal,
  created-at: uint,
  voting-deadline: uint,
  proposal-type: (string-ascii 20),
  status: (string-ascii 20),
  yes-votes: uint,
  no-votes: uint,
  required-quorum: uint
}
```

### Space Record
```clarity
{
  space-id: uint,
  name: (string-ascii 50),
  space-type: (string-ascii 30),
  capacity: uint,
  hourly-rate: uint,
  amenities: (string-ascii 200),
  is-available: bool,
  total-bookings: uint
}
```

### Booking Record
```clarity
{
  booking-id: uint,
  member-id: uint,
  space-id: uint,
  start-time: uint,
  end-time: uint,
  booking-date: uint,
  status: (string-ascii 20),
  total-cost: uint
}
```

## Getting Started

### Prerequisites
- Clarinet CLI tool
- Basic understanding of Clarity language
- Stacks wallet for testing

### Installation
```bash
# Navigate to project directory
cd WorkDAO

# Check contract syntax
clarinet check

# Run tests
clarinet test

# Deploy to testnet
clarinet deploy --testnet
```

### Basic Usage

#### For Members
1. Register as a DAO member
2. Choose membership tier (Basic/Premium/Founding)
3. Participate in governance by voting on proposals
4. Book co-working spaces and meeting rooms
5. Create proposals for space improvements

#### For Space Managers
1. Add new spaces to the inventory
2. Set pricing and availability
3. Monitor space utilization
4. Manage booking conflicts
5. Update space amenities and features

## Governance Examples

### Proposal Types
- **Space Policies**: Booking rules, usage guidelines
- **Facility Improvements**: New equipment, renovations
- **Membership Changes**: Fee adjustments, tier benefits
- **Community Events**: Workshops, networking sessions

## Technical Specifications

- **Blockchain**: Stacks blockchain
- **Smart Contract Language**: Clarity
- **Governance Model**: Democratic DAO
- **Voting Mechanism**: Membership-tier weighted voting
- **Security**: Principal-based authentication

## License

MIT License - Open source co-working space management

---

**WorkDAO** - Democratizing workspace management through blockchain governance
