# HART (High-Speed Asynchronous Rudimentary Telemetry)

## Topology Overview (Matched to Floorplan Sketch)
HART is a dual-fabric, asynchronous diagonal-mesh telemetry network designed to collect die-level metrics without stalling primary compute tiles.

### 1. Left Cluster (2x2 Orange Compute Fabric)
- **Compute Nodes:** 4 primary tiles arranged in a 2x2 grid.
- **Switch Fabric:** 1 central diamond hub + 4 cardinal/diagonal sub-routers with a yellow perimeter collector ring.

### 2. Right Array (4x4 Magenta Compute Fabric)
- **Compute Nodes:** 16 high-density tiles arranged in a 4x4 grid.
- **Switch Fabric:** Interleaved diagonal diamond routers at interstitial tile junctions + perimeter edge bridges.

### 3. Inter-Fabric Cross-Coupled Bridge (3-Stage X-Repeater)
- **Handshake:** 4-phase asynchronous `req`/`ack` bundled-data links with cross-coupled repeater cells bridging the 2x2 and 4x4 fabrics.
