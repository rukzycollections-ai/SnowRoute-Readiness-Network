## Overview

This PR introduces the foundational smart contracts for the SnowRoute-Readiness-Network, a decentralized winter operations coordination system built on the Stacks blockchain.

## Contracts Added

### route-asset-registry.clar (286 lines)
Core infrastructure registry managing streets, corridors, hospitals, and school zones requiring snow removal.

**Features:**
- Asset registration with priority levels (Critical/High/Medium/Low)
- Location-based metadata tracking (surface type, slope grade, traffic volume)
- Authorization system for registrars
- Statistical indexing by priority and asset type
- Asset lifecycle management (activate/deactivate)

**Key Functions:**
- `register-asset` - Register new infrastructure assets
- `update-asset-metadata` - Add detailed asset information
- `update-asset-priority` - Modify priority levels
- `add-authorized-registrar` - Manage registrar permissions
- `get-assets-by-priority` - Query assets by priority level

### snowpack-oracle.clar (353 lines)
Multi-source data fusion oracle for real-time snow accumulation tracking.

**Features:**
- Three data source types: radar, sensors, crowd reports
- Weighted depth calculations based on confidence scores
- Reporter reputation tracking with accuracy scoring
- Location-specific accumulation monitoring
- Data freshness validation (24-hour staleness threshold)
- Alert system for threshold-based notifications

**Key Functions:**
- `submit-snow-report` - Submit snow depth readings
- `update-location-accumulation` - Update location-specific data
- `verify-report` - Admin verification of submissions
- `set-location-alert` - Configure location alerts
- `get-reporter-reputation` - Query reporter accuracy

## Technical Implementation

Both contracts follow clean Clarity patterns:
- No cross-contract calls or trait dependencies
- Comprehensive error handling with descriptive codes
- Read-only functions for efficient data queries
- Private helper functions for code organization
- Authorization controls protecting critical operations

## Data Structures

**route-asset-registry:**
- 5 maps: assets, asset-metadata, priority-index, type-index, registrar-assets
- 3 data vars: asset-id-nonce, total-assets, authorized-registrars

**snowpack-oracle:**
- 5 maps: snow-reports, location-accumulation, source-statistics, reporter-reputation, location-alerts
- 4 data vars: report-id-nonce, total-reports, authorized-reporters, oracle-admin

## Validation

All contracts pass `clarinet check` with clean syntax validation.

## Use Cases

1. **Municipal coordination** - Track assets and snow conditions across service areas
2. **Emergency access** - Prioritize critical routes (hospitals, emergency corridors)
3. **Community engagement** - Crowd-sourced snow reporting with reputation incentives
4. **Data-driven operations** - Multi-source fusion for accurate accumulation estimates

## Next Steps

Future enhancements could include:
- Plow dispatcher contract for route optimization
- Service credit market for operator incentives
- Citizen bounty system for proof verification
- Cross-location analytics and reporting
