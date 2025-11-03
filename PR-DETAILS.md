## Overview

This PR introduces the indexer-auction contract, a sophisticated auction engine for managing bids and settlements for indexer resources. The contract provides a complete auction lifecycle with advanced features like bid extension and deposit tracking.

## Changes

### New Contract: indexer-auction.clar

A comprehensive auction system implementing:

**Core Functionality:**
- Auction creation and lifecycle management
- Real-time bid processing and validation
- Automated settlement mechanisms
- Bid deposit tracking and refunds
- Anti-sniping protection with auction extensions

**Key Features:**
- **Auction Management**: Create auctions with resource IDs, starting prices, and durations
- **Dynamic Bidding**: Place bids with automatic outbid detection
- **Smart Extensions**: Automatically extend auctions when bids occur near the end
- **Deposit System**: Track bidder deposits with secure withdrawal for losers
- **Cancellation**: Allow creators to cancel auctions without bids

**Technical Details:**
- 282 lines of production-ready Clarity code
- Multiple data structures for efficient state management
- Comprehensive error handling
- Read-only functions for auction queries
- Administrative configuration functions

### Data Structures

- **auctions**: Complete auction state including status and winner
- **bids**: Individual bid records with timestamps
- **bidder-deposits**: Tracks deposits for refund processing
- **auction-resources**: Maps resources to active auctions

### Auction Parameters

- Minimum bid increment: 100,000 micro-STX
- Auction extension: 10 blocks
- Extension threshold: 5 blocks before end

### Auction Lifecycle

1. **Active**: Accepting bids
2. **Ended**: No longer accepting bids
3. **Settled**: Winner determined and settlement complete
4. **Cancelled**: Creator cancelled before any bids

## Testing

Contract passes `clarinet check` with zero errors or warnings.

## Benefits

1. **Fairness**: Anti-sniping protection ensures fair bidding
2. **Transparency**: All auction activity recorded on-chain
3. **Security**: Deposit tracking prevents fraud
4. **Flexibility**: Configurable parameters for different use cases
5. **Efficiency**: Optimized data structures for gas savings

## Next Steps

- Integrate with indexer resource allocation system
- Add price discovery analytics
- Implement batch auction support
- Deploy to testnet for community testing
