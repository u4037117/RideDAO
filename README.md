
RideDAO is a blockchain-based decentralized autonomous organization that manages a ride-sharing network. This smart contract enables drivers to join the network, riders to request and pay for rides, and the community to govern the platform through decentralized voting mechanisms.

## Features

### Core Functionality
- **Driver Registration**: Drivers can register and stake tokens to join the network
- **Ride Requests**: Riders can request rides and make payments
- **Ride Completion**: Drivers can complete rides and receive payments
- **Reputation System**: Track driver and rider ratings
- **Fee Distribution**: Automatic fee collection and distribution

### DAO Governance
- **Proposal Creation**: Members can create governance proposals
- **Voting System**: Token-based voting on proposals
- **Parameter Updates**: Change platform fees, minimum stakes, etc.
- **Treasury Management**: Manage DAO funds

### Economic Model
- **Token Staking**: Drivers must stake tokens to participate
- **Dynamic Pricing**: Base fare with distance and time multipliers
- **Platform Fees**: Percentage-based fees for DAO treasury
- **Reward System**: Performance-based token rewards

## Smart Contract Architecture

### Data Structures
- **Drivers**: Registration status, stake amount, rating, earnings
- **Rides**: Ride details, status, payment information
- **Proposals**: Governance proposals with voting data
- **Members**: DAO membership and voting power

### Key Functions
- `register-driver`: Register as a driver with stake
- `request-ride`: Create a new ride request
- `complete-ride`: Mark ride as completed and process payment
- `create-proposal`: Submit governance proposal
- `vote-on-proposal`: Cast vote on active proposal
- `execute-proposal`: Execute passed proposal

## Getting Started

### Prerequisites
- Clarinet CLI installed
- STX tokens for testing
- Basic understanding of Clarity smart contracts

### Installation
1. Clone this repository
2. Navigate to the project directory
3. Run `clarinet check` to verify contract syntax
4. Run `clarinet test` to execute test suite

### Testing
```bash
# Check contract syntax
clarinet check

# Run all tests
clarinet test

# Run specific test file
clarinet test tests/ride-dao_test.ts
```

## Usage Examples

### For Drivers
1. Register as a driver with minimum stake
2. Set availability and location
3. Accept ride requests
4. Complete rides to earn tokens and reputation

### For Riders
1. Request a ride with pickup/destination
2. Pay the calculated fare
3. Rate the driver after ride completion

### For DAO Members
1. Create proposals to change platform parameters
2. Vote on active proposals
3. Participate in governance decisions

## Economic Parameters

- **Minimum Driver Stake**: 1000 STX
- **Platform Fee**: 10% of ride fare
- **Base Fare**: 500 microSTX
- **Per-km Rate**: 100 microSTX
- **Per-minute Rate**: 50 microSTX
- **Voting Period**: 1440 blocks (~10 days)

## Security Features

- **Access Control**: Role-based permissions
- **Input Validation**: Comprehensive parameter checking
- **Reentrancy Protection**: Safe state updates
- **Emergency Controls**: Circuit breakers for critical functions

## Development

### Contract Structure
```
contracts/
├── ride-dao.clar          # Main contract with all functionality
```

### Testing
```
tests/
├── ride-dao_test.ts       # Comprehensive test suite
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Submit a pull request

## License

This project is licensed under the MIT License.

## Support

For questions and support, please open an issue in the GitHub repository.