# Bastion: Digital Twin Management Protocol

A decentralized protocol for managing IoT device digital twins with verifiable data integrity, monetization capabilities, and cross-device synchronization on the Stacks blockchain.

## Overview

Bastion transforms IoT device management by bringing digital twin technology to Web3. It enables device owners to create immutable, verifiable digital representations of their IoT devices, monetize their data streams, and coordinate device fleets through decentralized synchronization groups.

### Key Features

**Digital Twin Management**
- Create verifiable digital representations of physical IoT devices
- Maintain synchronized state between physical devices and on-chain twins
- Merkle-proof based data verification for gas efficiency
- Time-series snapshot storage with consensus validation

**Data Marketplace**
- Monetize device data through tiered subscription model (Basic, Premium, Enterprise)
- Automated revenue distribution with protocol fees
- Access control management for data consumers
- Real-time analytics tracking for twin performance

**Oracle Validation Network**
- Stake-based oracle registration for data validation
- Reputation system with slashing mechanisms
- Cooldown periods to prevent spam
- Consensus-weighted validation for data integrity

**Device Synchronization**
- Create synchronization groups for coordinated device management
- Multiple sync policies: manual, automatic, consensus-based
- Cross-device state coordination for IoT fleets
- Atomic group operations

**Governance**
- Community-driven protocol upgrades
- Proposal creation and voting mechanisms
- Time-locked execution for safety
- Stake-weighted governance (extensible)

## Architecture

### Core Components

**Device Registry**
- Stake-based device registration (minimum 1 STX)
- Reputation scoring system
- Device lifecycle management (activation/deactivation)
- Manufacturer and device type tracking

**Digital Twin Engine**
- State hash storage for efficient verification
- Metadata URI for off-chain data references
- Access control lists (up to 10 principals per twin)
- Lock mechanism for atomic operations

**Validation Layer**
- Oracle network for data verification
- Consensus-weighted validation scores
- Slashing for malicious behavior
- Reputation-based oracle ranking

**Marketplace Module**
- Three-tier subscription system
- Automated payment processing with STX
- Protocol fee collection (configurable, max 10%)
- Subscription lifecycle management

### Data Storage Strategy

Bastion uses a hybrid storage approach to optimize for both gas efficiency and data integrity:

- **On-chain**: State hashes, merkle roots, access control, metadata references
- **Off-chain**: Full device data, detailed metrics, historical archives
- **Snapshots**: Time-series data stored at block heights for historical queries

## Smart Contract Functions

### Device Management

#### `register-device`
Register a new IoT device with the protocol.

**Parameters:**
- `device-id` (string-ascii 64): Unique device identifier
- `device-type` (string-ascii 32): Device category (e.g., "sensor", "actuator")
- `manufacturer` (string-ascii 64): Device manufacturer name
- `stake-amount` (uint): Stake amount in microSTX (min 1,000,000)

**Returns:** `(ok true)` on success

```clarity
(contract-call? .bastion register-device 
  "device-001" 
  "temperature-sensor" 
  "AcmeCorp" 
  u1000000)
```

#### `deactivate-device`
Deactivate a device and return stake to owner.

**Parameters:**
- `device-id` (string-ascii 64): Device to deactivate

**Returns:** `(ok true)` on success

#### `update-device-reputation`
Update device reputation score (oracle-only function).

**Parameters:**
- `device-id` (string-ascii 64): Target device
- `delta` (int): Reputation change (positive or negative)

**Returns:** `(ok new-reputation)` on success

### Digital Twin Operations

#### `create-digital-twin`
Create a digital twin for a registered device.

**Parameters:**
- `twin-id` (string-ascii 64): Unique twin identifier
- `device-id` (string-ascii 64): Associated device
- `initial-state-hash` (buff 32): Initial state hash
- `metadata-uri` (string-utf8 256): URI for off-chain metadata

**Returns:** `(ok true)` on success

```clarity
(contract-call? .bastion create-digital-twin 
  "twin-001" 
  "device-001" 
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef
  u"ipfs://QmX...")
```

#### `sync-twin-state`
Synchronize twin state with latest device data.

**Parameters:**
- `twin-id` (string-ascii 64): Twin to update
- `new-state-hash` (buff 32): Updated state hash
- `data-hash` (buff 32): Hash of current data point
- `merkle-root` (buff 32): Merkle root for verification

**Returns:** `(ok true)` on success

```clarity
(contract-call? .bastion sync-twin-state 
  "twin-001" 
  0xabcd... 
  0xef01... 
  0x2345...)
```

#### `grant-twin-access`
Grant read access to a twin.

**Parameters:**
- `twin-id` (string-ascii 64): Twin to share
- `grantee` (principal): Address to grant access

**Returns:** `(ok true)` on success

#### `revoke-twin-access`
Revoke previously granted access.

**Parameters:**
- `twin-id` (string-ascii 64): Twin to restrict
- `revokee` (principal): Address to revoke access

**Returns:** `(ok true)` on success

#### `lock-twin` / `unlock-twin`
Lock or unlock a twin to prevent/allow updates.

**Parameters:**
- `twin-id` (string-ascii 64): Twin to lock/unlock

**Returns:** `(ok true)` on success

### Oracle Network

#### `register-oracle`
Register as a data validation oracle.

**Parameters:**
- `stake` (uint): Stake amount in microSTX (min 1,000,000)

**Returns:** `(ok true)` on success

```clarity
(contract-call? .bastion register-oracle u5000000)
```

#### `validate-twin-data`
Validate a twin data snapshot (oracle-only).

**Parameters:**
- `twin-id` (string-ascii 64): Twin to validate
- `block-height-to-validate` (uint): Snapshot block height
- `is-valid` (bool): Validation result

**Returns:** `(ok true)` on success

**Note:** Oracles must wait for cooldown period (6 blocks) between validations.

#### `slash-oracle`
Slash a malicious oracle (admin-only).

**Parameters:**
- `oracle-principal` (principal): Oracle to slash

**Returns:** `(ok true)` on success

### Data Marketplace

#### `subscribe-to-twin-data`
Purchase subscription to access twin data.

**Parameters:**
- `twin-id` (string-ascii 64): Twin to subscribe to
- `tier` (uint): Subscription tier (1=Basic, 2=Premium, 3=Enterprise)
- `payment` (uint): Payment amount in microSTX

**Returns:** `(ok true)` on success

**Subscription Tiers:**
- Basic (tier 1): ~1 day (144 blocks)
- Premium (tier 2): ~1 week (1,008 blocks)
- Enterprise (tier 3): ~1 month (4,320 blocks)

```clarity
(contract-call? .bastion subscribe-to-twin-data 
  "twin-001" 
  u2 
  u10000000)
```

#### `access-twin-data`
Access subscribed twin data (increments usage counter).

**Parameters:**
- `twin-id` (string-ascii 64): Twin to access

**Returns:** `(ok true)` on success

### Synchronization Groups

#### `create-sync-group`
Create a synchronization group for coordinated device management.

**Parameters:**
- `group-id` (string-ascii 64): Unique group identifier
- `twin-ids` (list 50 (string-ascii 64)): Twins to include
- `sync-policy` (uint): Sync policy (0=manual, 1=automatic, 2=consensus)

**Returns:** `(ok true)` on success

```clarity
(contract-call? .bastion create-sync-group 
  "group-001" 
  (list "twin-001" "twin-002" "twin-003") 
  u1)
```

#### `trigger-group-sync`
Manually trigger synchronization for a group.

**Parameters:**
- `group-id` (string-ascii 64): Group to synchronize

**Returns:** `(ok true)` on success

### Governance

#### `create-proposal`
Create a governance proposal.

**Parameters:**
- `description` (string-utf8 256): Proposal description

**Returns:** `(ok proposal-id)` on success

```clarity
(contract-call? .bastion create-proposal 
  u"Reduce protocol fee to 1.5%")
```

#### `vote-on-proposal`
Vote on an active proposal.

**Parameters:**
- `proposal-id` (uint): Proposal to vote on
- `vote-for` (bool): Vote direction (true=for, false=against)

**Returns:** `(ok true)` on success

### Administrative Functions

#### `update-protocol-fee`
Update the protocol fee rate (admin-only).

**Parameters:**
- `new-fee` (uint): New fee in basis points (max 1000 = 10%)

**Returns:** `(ok true)` on success

#### `set-treasury`
Update the treasury address (admin-only).

**Parameters:**
- `new-treasury` (principal): New treasury address

**Returns:** `(ok true)` on success

#### `toggle-protocol`
Enable or disable the protocol (admin-only).

**Parameters:**
- `enabled` (bool): Protocol status

**Returns:** `(ok true)` on success

### Read-Only Functions

#### `get-device`
Retrieve device information.

**Parameters:**
- `device-id` (string-ascii 64)

**Returns:** Device details or `none`

#### `get-digital-twin`
Retrieve digital twin information.

**Parameters:**
- `twin-id` (string-ascii 64)

**Returns:** Twin details or `none`

#### `get-twin-snapshot`
Retrieve a specific data snapshot.

**Parameters:**
- `twin-id` (string-ascii 64)
- `block-height-val` (uint)

**Returns:** Snapshot details or `none`

#### `get-oracle-info`
Retrieve oracle information and statistics.

**Parameters:**
- `oracle` (principal)

**Returns:** Oracle details or `none`

#### `get-subscription`
Retrieve subscription details.

**Parameters:**
- `subscriber` (principal)
- `twin-id` (string-ascii 64)

**Returns:** Subscription details or `none`

#### `get-twin-analytics`
Retrieve analytics for a twin.

**Parameters:**
- `twin-id` (string-ascii 64)

**Returns:** Analytics data or `none`

#### `get-sync-group`
Retrieve synchronization group details.

**Parameters:**
- `group-id` (string-ascii 64)

**Returns:** Group details or `none`

#### `get-proposal`
Retrieve governance proposal details.

**Parameters:**
- `proposal-id` (uint)

**Returns:** Proposal details or `none`

#### `get-protocol-stats`
Retrieve overall protocol statistics.

**Returns:** Protocol metrics including total devices, twins, fees, and treasury

#### `is-subscription-active`
Check if a subscription is currently active.

**Parameters:**
- `subscriber` (principal)
- `twin-id` (string-ascii 64)

**Returns:** `(ok true)` or `(ok false)`

#### `get-device-reputation`
Retrieve device reputation score.

**Parameters:**
- `device-id` (string-ascii 64)

**Returns:** `(ok reputation-score)` or error

## Use Cases

### Industrial IoT Fleet Management

A manufacturing company can register all factory sensors as devices, create digital twins, and organize them into synchronization groups. Real-time production data is validated by oracles and monetized through enterprise subscriptions to supply chain partners.

### Smart City Infrastructure

Municipal IoT devices (traffic sensors, air quality monitors, smart lighting) are registered with verifiable digital twins. Cities can monetize anonymized data streams while maintaining control through access management. Oracle validation ensures data integrity for critical infrastructure decisions.

### Consumer IoT Data Monetization

Individual users register smart home devices and create digital twins for their data. They can subscribe to aggregated neighborhood data (weather, energy usage) while monetizing their own device data through the marketplace.

### Supply Chain Verification

Logistics companies register tracking devices for shipments. Digital twins maintain immutable records of location, temperature, and handling data. Oracles validate sensor readings, and customers can subscribe to real-time tracking data.

### Energy Grid Management

Smart meters and grid sensors are registered as devices with digital twins tracking energy production and consumption. Synchronization groups coordinate grid sections, and data marketplace enables peer-to-peer energy trading with verified consumption data.

## Security Considerations

### Stake-Based Economic Security

All participants (device owners and oracles) must stake STX tokens, creating economic incentives for honest behavior. Malicious actors risk losing their stake through slashing mechanisms.

### Access Control

- Device owners have exclusive control over their devices and twins
- Access control lists limit data access to authorized principals
- Lock mechanisms prevent unauthorized state changes during critical operations

### Data Integrity

- Merkle root storage enables efficient verification of large datasets
- Oracle consensus ensures validated data integrity
- Reputation scoring penalizes unreliable oracles and devices

### Cooldown Mechanisms

Oracle validation cooldowns (6 blocks) prevent spam and reduce gas costs while maintaining regular validation cycles.

### Administrative Safeguards

- Protocol fee capped at 10% to protect users
- Treasury address can be updated for operational flexibility
- Emergency protocol disable function for critical vulnerabilities

## Economic Model

### Revenue Streams

**For Device Owners:**
- Subscription fees from data consumers (minus protocol fee)
- Stake returns upon device deactivation
- Reputation rewards for reliable data provision

**For Oracles:**
- Reputation increases for successful validations
- Future enhancement: Direct validation rewards
- Stake returns upon graceful exit

**For Protocol:**
- 2.5% default protocol fee on all subscriptions (configurable)
- Slashed stakes from malicious actors
- Treasury accumulation for ecosystem development

### Cost Structure

**Device Registration:** Minimum 1 STX stake
**Oracle Registration:** Minimum 1 STX stake
**Data Subscriptions:** Variable based on tier and device owner pricing
**State Updates:** Standard Stacks transaction fees

## Integration Guide

### For Device Manufacturers

1. Register device with unique identifier and manufacturer info
2. Implement off-chain data collection and hashing
3. Create digital twin with metadata URI pointing to device specs
4. Implement periodic sync calls with merkle proofs
5. Set subscription pricing and access policies

### For Data Consumers

1. Browse available twins via read-only functions
2. Purchase subscription at desired tier
3. Access twin data within subscription period
4. Monitor subscription expiry and renew as needed

### For Oracles

1. Register with sufficient stake (minimum 1 STX)
2. Monitor twin data snapshots
3. Validate data authenticity by checking merkle proofs
4. Submit validation results within cooldown periods
5. Build reputation through consistent accuracy

### For DApp Developers

1. Query protocol stats to display marketplace overview
2. Fetch device and twin data for UI display
3. Implement subscription management interfaces
4. Build analytics dashboards from on-chain metrics
5. Create synchronization group management tools

## Testing

The contract includes comprehensive testing scenarios:

**Device Lifecycle Tests:**
- Registration with various stake amounts
- Activation and deactivation flows
- Reputation updates from authorized oracles

**Twin Management Tests:**
- Creation and state synchronization
- Access control grant and revoke
- Lock mechanisms during critical operations

**Oracle Network Tests:**
- Registration and validation flows
- Cooldown enforcement
- Slashing for malicious behavior

**Marketplace Tests:**
- Subscription purchase and expiry
- Payment distribution to owners and treasury
- Access verification for subscribers

**Synchronization Tests:**
- Group creation with multiple twins
- Policy enforcement (manual, automatic, consensus)
- Coordinated group updates

**Governance Tests:**
- Proposal creation and voting
- Time-locked execution
- Voting weight calculation

## Deployment

### Mainnet Deployment Steps

1. Verify contract compilation with Clarity tools
2. Audit smart contract for security vulnerabilities
3. Deploy to Stacks testnet for integration testing
4. Conduct economic model simulations
5. Deploy to Stacks mainnet
6. Initialize protocol with treasury address
7. Announce contract address to ecosystem

### Configuration Parameters

- `MIN_STAKE_AMOUNT`: 1,000,000 microSTX (1 STX)
- `DATA_FRESHNESS_WINDOW`: 144 blocks (~24 hours)
- `ORACLE_COOLDOWN`: 6 blocks (~1 hour)
- `CONSENSUS_THRESHOLD`: 66 (66% agreement required)
- `protocol-fee-rate`: 250 basis points (2.5%)

## Roadmap

**Phase 1: Core Protocol (Current)**
- Device and twin management
- Oracle validation network
- Basic data marketplace
- Synchronization groups

**Phase 2: Enhanced Economics**
- Oracle reward distribution
- Stake-weighted governance
- Dynamic fee adjustment based on network usage
- Liquidity pools for device data futures

**Phase 3: Cross-Chain Integration**
- Bridge to other blockchain networks
- Multi-chain device verification
- Interoperable digital twin standards
- Cross-chain data subscriptions

**Phase 4: Advanced Features**
- AI-powered anomaly detection for device data
- Automated synchronization policies
- Predictive maintenance alerts via oracles
- Decentralized device firmware updates

