# MeshChat Flutter App

Cross-platform Flutter mobile client for off-grid LoRa mesh messaging (BLE GATT + WebSocket relay fallback) and zero-cost hybrid dual-band file sharing.

## Features
- **Mesh Messaging:** Broadcast channels (`#LongFast`, `#Emergency`, `#FieldOps`) and Direct Messages with 237-byte LoRa packet framing, Hop Limit (TTL 1-7), Auto-ACK receipts, and Store-and-Forward queueing.
- **Zero-Cost File Sharing:** Computes real SHA-256 checksums, enforces the 1% ISM duty-cycle guard on Pure Sub-GHz LoRa mode, and streams chunked files over the Hybrid Dual-Band data plane or live relay.
- **Node Topology & BLE Scanner:** Discovers nearby Meshtastic/MeshCore BLE radios (`flutter_blue_plus`) and displays live peer SNR, battery, and hop counts.

## Quick Start

```bash
cd flutter_app
flutter pub get
flutter run --dart-define=RELAY_URL=wss://YOUR_APP_URL/ws
```

To run against a local Express dev server on Android Emulator:
```bash
flutter run --dart-define=RELAY_URL=ws://10.0.2.2:3000/ws
```
