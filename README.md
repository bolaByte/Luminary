# Luminary 🔭

**Decentralized Light Pollution Observatory Network**

Luminary is a Clarity smart contract deployed on the Stacks blockchain that enables a decentralized network of sky telescopes to submit, track, and synthesize luminosity data across geographic sectors. It is designed to support citizen science efforts around light pollution monitoring and celestial visibility research.

---

## Overview

Registered observers ("telescopes") stake STX as a pledge, then submit brightness readings for defined sky sectors. The contract validates incoming data, checks for anomalous jumps in brightness, and maintains both raw observation records and synthesized aggregate data per sector.

---

## Features

- **Telescope registration** with STX pledge as a quality guarantee
- **Per-sector luminosity observations** with brightness, granularity, and timestamp tracking
- **Anomaly detection** to reject implausible brightness changes (>20% deviation)
- **Synthesized data aggregation** including median, average, min, and max brightness
- **Data freshness enforcement** — observations older than ~24 hours are flagged as stale
- **Sector whitelisting** controlled by the Observatory Director
- **Pledge refund** on graceful telescope retirement

---

## Contract Constants

| Constant | Value | Description |
|---|---|---|
| `MIN-TELESCOPE-PLEDGE` | 1,000,000 µSTX (1 STX) | Minimum stake to register |
| `MAX-OBSERVATION-AGE` | 144 blocks (~24 hours) | Data freshness window |
| `MAX-ANOMALY` | 2,000 basis points (20%) | Maximum allowed brightness deviation |
| `MAX-GRANULARITY` | 18 | Maximum granularity decimal places |

---

## Roles

### Observatory Director
The `tx-sender` at contract deployment. Has exclusive authority to add and remove sectors from the observed-sectors whitelist.

### Sky Telescope (Observer)
Any principal that registers by staking 1 STX. Active telescopes can submit luminosity observations for whitelisted sectors.

---

## Public Functions

### `register-telescope`
Registers the caller as a sky telescope. Requires a minimum balance of 1 STX, which is transferred to the contract as a pledge.

```
(register-telescope) → (ok true)
```

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-TELESCOPE-ACTIVE`, `ERR-PLEDGE-REQUIRED`

---

### `retire-telescope`
Deactivates the caller's telescope and refunds their 1 STX pledge.

```
(retire-telescope) → (ok true)
```

**Errors:** `ERR-TELESCOPE-INACTIVE`, `ERR-TELESCOPE-IDLE`

---

### `submit-observation`
Submits a luminosity reading for a given sector. Validates the sector, brightness value, and granularity, and checks that the new reading does not deviate more than 20% from the prior observation.

```
(submit-observation (sector (string-ascii 32)) (brightness uint) (granularity uint)) → (ok true)
```

| Parameter | Description |
|---|---|
| `sector` | Sector coordinate string (1–32 alphanumeric chars) |
| `brightness` | Luminosity value (must be > 0) |
| `granularity` | Decimal precision (0–18) |

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-TELESCOPE-IDLE`, `ERR-SECTOR-UNKNOWN`, `ERR-BRIGHTNESS-ERROR`, `ERR-GRANULARITY-ERROR`, `ERR-ANOMALY-EXTREME`

---

### `add-observed-sector` *(admin only)*
Adds a sector coordinate to the whitelist. Only callable by the Observatory Director.

```
(add-observed-sector (sector (string-ascii 32))) → (ok true)
```

---

### `remove-observed-sector` *(admin only)*
Removes a sector coordinate from the whitelist.

```
(remove-observed-sector (sector (string-ascii 32))) → (ok true)
```

---

## Read-Only Functions

| Function | Description |
|---|---|
| `get-telescope-info (principal)` | Returns telescope registration data |
| `get-luminosity-observation (sector)` | Returns the latest raw observation for a sector |
| `get-synthesized-data (sector)` | Returns aggregated synthesis data for a sector |
| `get-latest-synthesis (sector)` | Returns synthesis data, erroring if stale (>144 blocks old) |
| `is-observatory-operational` | Returns whether the observatory is active |
| `get-total-telescopes` | Returns the count of registered telescopes |
| `is-valid-telescope (principal)` | Returns true if telescope is active and sufficiently pledged |
| `calculate-anomaly (uint uint)` | Returns the basis-point deviation between two brightness values |

---

## Data Maps

| Map | Key | Description |
|---|---|---|
| `sky-telescopes` | `principal` | Telescope registration and stats |
| `luminosity-observations` | `sector` | Latest raw observation per sector |
| `synthesized-data` | `sector` | Aggregated brightness data per sector |
| `observation-records` | `{sector, telescope}` | Individual observation records for synthesis |
| `telescope-pledges` | `principal` | Pledge amounts per telescope |
| `observed-sectors` | `sector` | Whitelisted sector identifiers |

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u600` | `ERR-NOT-AUTHORIZED` | Caller lacks required permissions |
| `u601` | `ERR-TELESCOPE-ACTIVE` | Telescope is already registered |
| `u602` | `ERR-TELESCOPE-INACTIVE` | Telescope is not registered |
| `u603` | `ERR-BRIGHTNESS-ERROR` | Invalid brightness value |
| `u604` | `ERR-ANCIENT-DATA` | Observation data is too old |
| `u605` | `ERR-PLEDGE-REQUIRED` | Insufficient STX balance to register |
| `u606` | `ERR-TELESCOPE-IDLE` | Telescope is registered but not observing |
| `u607` | `ERR-ANOMALY-EXTREME` | Brightness deviation exceeds 20% threshold |
| `u608` | `ERR-SECTOR-UNKNOWN` | Sector is not in the observed whitelist |
| `u609` | `ERR-GRANULARITY-ERROR` | Granularity value out of range |

---

## Example Usage

```clarity
;; 1. Register as a telescope (requires 1 STX)
(contract-call? .luminary register-telescope)

;; 2. Submit a brightness observation
(contract-call? .luminary submit-observation "NGC-4889-NE" u5432 u6)

;; 3. Read the observation back
(contract-call? .luminary get-luminosity-observation "NGC-4889-NE")

;; 4. Retire and reclaim pledge
(contract-call? .luminary retire-telescope)
```

---

## Development & Deployment

This contract is written in [Clarity](https://docs.stacks.co/docs/clarity/), the smart contract language for the Stacks blockchain.

**Requirements:**
- [Clarinet](https://github.com/hirosystems/clarinet) for local development and testing
- [Stacks wallet](https://wallet.hiro.so/) for mainnet/testnet deployment

**Run tests locally:**
```bash
clarinet test
```

**Check contract syntax:**
```bash
clarinet check
```