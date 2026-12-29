# MeshChat application documentation

Version: `1.0.0+1`  
Platform: Android 8.0 / API 26 and later  
Application ID: `org.meshchat.meshchat`  
Documentation date: 14 December 2026

This document describes the current source in this repository, including text messaging, file sharing, and voice notes. Dependency versions come from `pubspec.lock`. Features and limits below describe the implementation; they do not imply physical-device certification or an independent security audit.

## Contents

1. [Purpose and capabilities](#purpose-and-capabilities)
2. [Screens and user functions](#screens-and-user-functions)
3. [Connecting devices](#connecting-devices)
4. [Architecture and source layout](#architecture-and-source-layout)
5. [Packages and platform APIs used](#packages-and-platform-apis-used)
6. [Local network API](#local-network-api)
7. [Flutter-to-Android API](#flutter-to-android-api)
8. [Core Dart service API](#core-dart-service-api)
9. [Storage and security](#storage-and-security)
10. [Permissions](#permissions)
11. [Limits and recovery behavior](#limits-and-recovery-behavior)
12. [Development and verification](#development-and-verification)

## Purpose and capabilities

MeshChat lets nearby Android devices exchange messages and files without an internet connection. Devices communicate through a common Wi-Fi network, a phone hotspot, Bluetooth Classic, or a Wi-Fi Direct group. A phone can host the local relay; no separately deployed server is required.

The application supports:

- A local identity and editable display name, without account registration.
- Direct text conversations with verified contacts.
- Public channel broadcasts to nearby connected users.
- Offline text queues, bounded forwarding, and signed destination receipts.
- File offers with recipient consent, transfer progress, and integrity verification.
- Recorded voice notes with preview, recipient consent, and playback.
- Encrypted local history and attachments, retained across restarts.
- Contact approval, blocking, and configurable relay participation.

There is no cloud API, REST backend, cloud account service, push notification integration, or external messaging service in the runtime implementation. The APIs used are Dart socket APIs, Flutter packages, custom platform channels, and Android system APIs. Development tools may need internet access to download dependencies.

## Screens and user functions

### First launch and profile

First launch asks for a display name of 1-32 characters after trimming. The app generates signing and key-exchange identities locally and saves them with the profile. Subsequent launches restore that identity and open the inbox. Settings lets the user rename the profile while retaining identity and history.

### Chat

The direct-message inbox starts empty and lists real conversations, sorted by the latest text, voice note, or file exchange. Previously active conversations remain visible when a contact is offline. Newly discovered contacts appear in Nearby until a conversation begins.

Direct conversations support text, file attachments, and voice notes. Private direct messaging is enabled by default and requires both users to compare fingerprints and approve each other. Text can queue while offline once the recipient's identity is known and trusted.

Message status distinguishes local queueing, transmission, relay acceptance, destination receipt, expiry, and failure. A relay accepting a message does not establish that the destination received it. Destination receipt does not mean that a person read the message.

Broadcast uses these fixed protocol channel IDs:

| Display name | Protocol ID | Behavior |
| --- | --- | --- |
| Everyone nearby | `#LongFast` | Default public channel. |
| Group updates | `#FieldOps` | Additional public channel; no membership access control. |
| Urgent updates | `#Emergency` | Additional public channel; no emergency-service integration. |

All channel text is signed but unencrypted. Channel messages have no per-recipient delivery confirmation. A paperclip in Broadcast opens direct file sharing and asks for one recipient.

### Nearby

Nearby lists discovered identities and their connectivity details. Users can compare a contact's combined signing/exchange-key fingerprint, approve the contact, remove approval, or block it. Display names alone do not prove identity. A changed exchange key removes existing approval.

### Connect

Connect provides LAN/hotspot hosting, relay discovery, manual IP/port connection, and disconnect controls. Expandable Bluetooth and Wi-Fi Direct sections expose device discovery and connection operations. It also opens Android wireless settings when needed.

The older README terminology **Nodes** and **Radio** corresponds to the current **Nearby** and **Connect** tabs.

### Files

Users select a direct recipient and a readable device file up to 10 MiB. The receiver sees an offer and must accept or reject it before data is accepted. Transfers show progress, cancellation, and verification status. Only verified received files can be saved or shared through Android's share sheet.

Verification checks both total byte count and SHA-256. Files are sent to one direct recipient, rather than a public channel. Interrupted transfers require a new offer and consent.

### Voice notes

In a direct conversation, the microphone control opens a recorder when the text composer is empty. The user starts recording, stops to preview, and sends or discards the note. Recording is capped at 60 seconds; microphone access is requested when recording starts. Leaving the foreground cancels an active recording.

Notes use AAC audio in an M4A container, configured at 44.1 kHz and 64 kbit/s. The UI stops at 60 seconds; the native recorder has a 65-second backstop. Voice notes reuse the direct file-offer/chunk protocol, with optional `kind: "voice"` and `durationMs` manifest fields. The recipient accepts or declines inline. Received audio becomes playable after size/hash verification. Sent voice-note attachments are also retained locally for playback after restart.

### Settings

Settings exposes the display name, private messaging mode, relay participation, hop budget, discovery expiry, local diagnostics, and clear-history action. Turning off private messaging requires an explicit UI confirmation because direct payloads become readable on the transport.

Clear history deletes local messages, queued packets, transfer records, and stored attachments, including saved voice notes. It retains identity, contact trust, and settings. Remote copies and files already exported to other applications remain outside its control.

## Connecting devices

### LAN or hotspot

1. Install MeshChat on both devices and save a display name on each.
2. Connect both to the same Wi-Fi network, or create a hotspot in Android settings and connect the second phone. Internet access is optional.
3. On the first phone, open **Connect > Start connection**. The default relay port is `3000`.
4. On the second phone, use **Find nearby devices** and select the relay. Alternatively, expand **Connect manually**, enter the first phone's local IPv4 address and port, and select **Join connection**.
5. Public broadcasts are available over the link. For private direct messages, compare fingerprints in Nearby on both phones and approve each identity.
6. Keep the app open while hosting, recording, or transferring.

UDP discovery can fail on networks that block broadcasts. Manual connection still requires IP reachability; access-point client isolation can prevent communication even when both phones use the same Wi-Fi.

### Bluetooth Classic

Pair the phones in Android settings. Start **Listen for peers** on the receiver and connect through **Paired phones** on the sender. MeshChat uses secure RFCOMM sockets and a fixed service UUID. Multiple Bluetooth links can participate in application forwarding when relay participation is enabled. Forwarding traffic received over Bluetooth requires approval of the origin identity at the relay.

BLE scan and temporary GATT connection controls are diagnostics. The app does not advertise a BLE MeshChat payload service; BLE is not the text/file messaging transport.

### Wi-Fi Direct

Create a group on one device, discover devices from the other, and connect. When Android reports a ready group, the owner starts the embedded LAN relay and the client connects to the owner address on port `3000`. If relay startup races with the connection attempt, connect manually once the owner's relay is ready.

Hardware support, permission grants, and Android Location-service state can affect discovery. Hotspot/LAN provides a fallback.

## Architecture and source layout

```mermaid
flowchart TD
    UI[Flutter screens] --> Service[MeshService]
    Service --> Protocol[Identity and protocol validation]
    Service --> Repository[Encrypted Repository]
    Repository --> SecureStorage[flutter_secure_storage]
    Service --> LAN[LanTransport]
    LAN --> Sockets[WebSocket and UDP sockets]
    Service --> Radio[RadioTransport]
    Radio --> NativeRadio[Android Bluetooth and Wi-Fi Direct]
    UI --> VoiceChannel[Voice platform channel]
    VoiceChannel --> NativeAudio[Android MediaRecorder and MediaPlayer]
```

The UI observes `MeshService`, a Flutter `ChangeNotifier`. Incoming packets are processed through a serialized queue. Service operations validate protocol data, update in-memory state, persist changes, and notify listeners. Transport adapters carry the same signed packet format.

| Source | Responsibility |
| --- | --- |
| [`lib/main.dart`](../lib/main.dart) | Bootstrap, protected-storage loading, onboarding, navigation, broadcasts, Nearby, Connect, Files, and Settings. |
| [`lib/ui/direct_messages.dart`](../lib/ui/direct_messages.dart) | Inbox, conversation history, and direct-chat interactions. |
| [`lib/ui/voice_messages.dart`](../lib/ui/voice_messages.dart) | Voice recorder sheet, consent controls, player, and lifecycle handling. |
| [`lib/ui/file_sharing.dart`](../lib/ui/file_sharing.dart) | Device file picker, file summary, and recipient-selection flow. |
| [`lib/ui/chat_models.dart`](../lib/ui/chat_models.dart) | Shared UI contact/file data types. |
| [`lib/ui/profile.dart`](../lib/ui/profile.dart) | Editable display-name dialog. |
| [`lib/ui/presentation.dart`](../lib/ui/presentation.dart) | Theme and reusable presentation widgets. |
| [`lib/core/mesh_service.dart`](../lib/core/mesh_service.dart) | Presence, trust, messaging, receipts, retries, forwarding, file consent, and verification. |
| [`lib/core/protocol.dart`](../lib/core/protocol.dart) | Identity generation, signing, encryption, canonical JSON, packet and manifest validation. |
| [`lib/core/repository.dart`](../lib/core/repository.dart) | Versioned encrypted state snapshots and vault-key loading. |
| [`lib/transport/lan.dart`](../lib/transport/lan.dart) | Embedded WebSocket host/client and UDP discovery. |
| [`lib/transport/radio.dart`](../lib/transport/radio.dart) | Dart adapter for native radio calls and events. |
| [`MainActivity.kt`](../android/app/src/main/kotlin/org/meshchat/meshchat/MainActivity.kt) | Android radio implementation and platform-channel registration. |
| [`VoiceAudio.kt`](../android/app/src/main/kotlin/org/meshchat/meshchat/VoiceAudio.kt) | Microphone permission, native recording/playback, and scratch-file cleanup. |
| [`RadioPermissionPolicy.kt`](../android/app/src/main/kotlin/org/meshchat/meshchat/RadioPermissionPolicy.kt) | Operation-specific Android runtime permission rules. |

## Packages and platform APIs used

### Flutter and Dart dependencies

Versions below are the resolved versions in [`pubspec.lock`](../pubspec.lock), rather than claims about the latest available releases.

| Package/API | Version | Use in this app |
| --- | --- | --- |
| Flutter SDK / Material | SDK-provided | Screens, navigation, widgets, lifecycle observation, and `ChangeNotifier` state updates. |
| `cryptography` | `2.9.0` | Ed25519 signatures, X25519 key agreement, HKDF-SHA256 derivation, AES-256-GCM encryption. |
| `crypto` | `3.0.8` | SHA-256 identity IDs, fingerprints, and attachment hashes. |
| `flutter_secure_storage` | `10.0.0` | Protected storage for the local vault key using Android Keystore-backed storage. |
| `path_provider` | `2.1.5` | Application-support and temporary directory paths. |
| `path_provider_android` | `2.2.22` | Pinned Android implementation of directory lookup. |
| `file_picker` | `10.3.10` | System device-file selection with `FilePicker.platform.pickFiles`. |
| `share_plus` | `10.1.4` | Export via `Share.shareXFiles` and Android's share sheet. |
| `dart:io` | Dart SDK | `HttpServer`, `WebSocket`, `RawDatagramSocket`, network interfaces, and filesystem access. |
| `dart:convert` / `dart:typed_data` | Dart SDK | JSON, UTF-8, Base64, and binary attachment handling. |
| Flutter `services` | Flutter SDK | `MethodChannel` and `EventChannel` bridge to Kotlin. |
| `flutter_test` / `flutter_lints` | SDK / `6.0.0` | Automated tests and static-analysis rules. |

### Android system APIs

| API | Use |
| --- | --- |
| `BluetoothManager`, `BluetoothAdapter`, `BluetoothDevice` | Adapter access, paired-device lookup, discoverability, and remote device connections. |
| `BluetoothServerSocket`, `BluetoothSocket` | Secure RFCOMM listening, connections, and binary-framed JSON transfer. |
| `BluetoothLeScanner`, `ScanCallback`, `BluetoothGattCallback` | BLE discovery and temporary diagnostic connections. |
| `WifiP2pManager`, `WifiP2pConfig`, `BroadcastReceiver` | Wi-Fi Direct discovery, group creation, connection, and owner-address events. |
| `WifiManager.MulticastLock` | Keeps Wi-Fi multicast reception available during discovery. |
| `Settings.ACTION_WIRELESS_SETTINGS` | Opens Android wireless settings. |
| `MediaRecorder` | Microphone capture to AAC/MPEG-4 audio. |
| `MediaPlayer`, `AudioAttributes` | Voice-note playback, duration, position, and completion handling. |
| `checkSelfPermission`, `requestPermissions` | Runtime permissions requested for the selected operation. |
| Android Keystore through `flutter_secure_storage` | Protects the key used to encrypt application state. |

## Local network API

### Endpoints and transport framing

| Interface | Address / framing | Purpose |
| --- | --- | --- |
| WebSocket | `ws://<local-ip>:3000/ws` by default | Bidirectional signed JSON packets. The port is configurable through the Dart host API. |
| UDP discovery | IPv4 broadcast `255.255.255.255:45454` | Sends `MESHCHAT_DISCOVER`; a host replies `MESHCHAT_RELAY:<port>` to the sender. |
| Bluetooth RFCOMM | Service UUID `2c4ebc8e-a6d9-4d83-84d2-73f6cbcb91b7` | Each frame is a 4-byte big-endian length followed by UTF-8 JSON bytes. |

The WebSocket server accepts upgrade requests at `/ws` while capacity remains. Other requests receive HTTP `404`; there are no REST resource routes. Manual LAN clients accept private, loopback, and link-local IPv4 literals, with ports `1-65535`. Hostnames, IPv6 addresses, and public IPv4 destinations are rejected by that client validator.

WebSocket heartbeat pings occur every 15 seconds, and connection attempts time out after 8 seconds. UDP discovery sends three probes one second apart. Discovery locates candidate hosts but does not authenticate them.

### Version 1 packet envelope

| Field | Type | Meaning |
| --- | --- | --- |
| `v` | integer | Protocol version, currently `1`. |
| `id` | string | 32-character URL-safe Base64 identifier generated from 24 random bytes. |
| `type` | string | One of the event types listed below. |
| `from` | string | Lowercase SHA-256 hex digest of the origin's Ed25519 public-key bytes. |
| `name` | string | Origin display name. |
| `key` | string | Base64 Ed25519 public key, decoding to 32 bytes. |
| `xkey` | string | Base64 X25519 public key, decoding to 32 bytes. |
| `to` | string | Peer ID, channel ID, or `*` for `hello` only. |
| `created` / `expires` | integers | Unix epoch milliseconds; maximum lifetime is 24 hours. |
| `budget` | integer | Signed original hop budget, `1-7`. |
| `data` | object | Plain event payload or encrypted payload wrapper. |
| `sig` | string | Base64 Ed25519 signature over canonical JSON excluding `sig` and `hops`. |
| `hops` | integer | Remaining forwarding budget, from `0` through `budget`; decremented by forwarding nodes. |

Canonical JSON sorts object keys recursively and preserves list order. The signature binds the origin, exchange key, destination, timestamps, original budget, and payload. Remaining `hops` is mutable and excluded from the signature. Validation rejects unsupported versions, invalid destinations/IDs, oversized frames, expired packets, creation times more than 60 seconds ahead, invalid key lengths, identity/key mismatches, and invalid signatures.

### Event types and payloads

This table describes `data` before encryption, or after successful decryption.

| Type | Payload fields | Purpose |
| --- | --- | --- |
| `hello` | `relay: bool` | Announces identity/presence to `*`; generated with a 30-second lifetime. |
| `text` | `body: string` | Nonempty text, at most 4,096 UTF-8 bytes. |
| `ack` | `id: string` or `chunk: string` | Signed destination receipt for a text packet, or acknowledgement of a chunk packet. |
| `relayAccepted` | `id: string` | Indicates that an intermediate relay queued the referenced text packet. |
| `offer` | `name`, `size`, `hash`, `count`; optional `kind`, `durationMs` | Proposes a direct attachment. The offer packet ID becomes the transfer ID. |
| `accept` | `id: string` | Receiver accepts an offered transfer. |
| `reject` | `id: string` | Receiver rejects the transfer. |
| `chunk` | `id`, `index`, `bytes` | Transfer ID, zero-based chunk index, and Base64 bytes. |
| `cancel` | `id: string` | Cancels a transfer. |
| `fileDone` | `id` with `hash`, or `request: true` | Reports receiver verification, or requests that verification confirmation. |

File manifests require a safe filename of at most 160 characters, a size from `0` to `10,485,760` bytes, a 64-character lowercase SHA-256 hex digest, and `count = ceil(size / 65536)`. Filenames cannot contain path separators or control characters, or equal `.` or `..`. Voice manifests additionally require `kind: "voice"`, an `.m4a` filename, and integer `durationMs` from `1` to `60000`.

### Encrypted payload format

Private payloads replace the event data with this wrapper:

```text
{ sealed: true, nonce: <Base64>, cipher: <Base64>,
  tag: <Base64>, context: <event type> }
```

The app derives a peer key using X25519 and HKDF-SHA256, then encrypts JSON with AES-256-GCM and a random 96-bit nonce. HKDF uses `MeshChat-v1` as its nonce/salt input and the sorted peer IDs as its info. Authenticated additional data binds `senderId:recipientId:eventType`. The receiver requires an approved sender and matching event context.

In private mode, direct text, file offers, acceptance, chunks, and completion payloads use encryption. Signed receipt and relay-acceptance packets remain readable; cancellation can also be sent as a signed plaintext control event. The receiver permits plaintext `ack`, `relayAccepted`, `cancel`, and `reject` control types. Public channels are always plaintext. Outer packet metadata remains visible on all transports.

### Delivery and forwarding

Locally sent text is persisted before transmission. A signed `ack` from the intended recipient marks it **Destination received**. Duplicate direct text packets can trigger a repeat receipt without adding another history entry.

Hosting a LAN relay or enabling relay participation permits forwarding. Forwarding decrements remaining hops, excludes the incoming link, and checks packet IDs and expiry. Bluetooth-origin forwarding additionally requires an approved origin. Relays can queue transit text and acknowledgement packets. These are bounded application forwarding rules, not an Android BLE mesh implementation.

File chunks are paced individually by signed acknowledgements, with a 20-second acknowledgement timeout. The receiver reconstructs the bytes, checks size and SHA-256, stores the verified attachment encrypted, and returns `fileDone`. Files and voice notes require a live connection and do not use the durable offline text queue.

## Flutter-to-Android API

These channels are internal Flutter/Kotlin interfaces, not HTTP endpoints. Their implementations are in `RadioTransport`, `MainActivity`, and `VoiceAudio`.

### `meshchat/radio` method channel

`RadioTransport.call(String method, [Json args = const {}])` invokes the following methods:

| Method | Arguments | Result / action |
| --- | --- | --- |
| `settings` | None | Opens Android wireless settings. |
| `multicast` | None | Acquires a Wi-Fi multicast lock if needed. |
| `bleScan` | None | Starts BLE scan; automatically stops after 12 seconds. |
| `bleConnect` | `address` | Temporary GATT connection, normally disconnected after 5 seconds. |
| `btPeers` | None | Returns paired-device maps with `name`, `address`, and `mode`. |
| `btListen` | None | Starts secure RFCOMM listening and requests 120 seconds of discoverability. |
| `btConnect` | `address` | Connects to the MeshChat RFCOMM service on the paired device. |
| `btSend` | `link`, `frame` | Writes a length-prefixed JSON frame to the selected socket. |
| `p2pDiscover` | None | Starts Wi-Fi Direct peer discovery. |
| `p2pCreate` | None | Creates a Wi-Fi Direct group. |
| `p2pConnect` | `address` | Requests a connection to a Wi-Fi Direct peer. |
| `stop` | None | Stops scans/listening, closes Bluetooth sockets, removes the P2P group, and releases the multicast lock. |

Most successful calls return `null`; device discovery and connection changes arrive as events. Errors use platform codes such as `PERMISSION`, `BUSY`, `BLUETOOTH`, `SEND`, `UNSUPPORTED`, `P2P`, and `RADIO`.

### `meshchat/radio-events` event channel

| Event `type` | Additional fields | Meaning |
| --- | --- | --- |
| `device` | `mode`, `address`, `name`; BLE also supplies `rssi` | Discovered BLE or Wi-Fi Direct device. |
| `btConnected` / `btDisconnected` | `link` | RFCOMM link opened or closed. |
| `data` | `link`, `frame` | Received Bluetooth JSON frame. |
| `p2pReady` | `owner`, `address` | Group ready; triggers owner hosting or client LAN connection. |
| `bleState` | `message` | BLE diagnostic connection state. |
| `error` | `message` | Radio or permission error. |

`RadioTransport` converts native `data` events into decoded packets tagged with a `bt:<link>` incoming-link ID.

### `meshchat/voice` method channel

| Method | Arguments | Result / action |
| --- | --- | --- |
| `start` | None | Requests microphone access when needed and starts recording. |
| `stop` | None | Stops recording, returns audio bytes as `Uint8List`, and removes the recording scratch file. |
| `cancel` | None | Releases the recorder and discards its scratch file. |
| `play` | `id`, `bytes` | Plays audio from private temporary cache; returns duration in milliseconds. |
| `position` | `id` | Returns `{playing: bool, position: int}` in milliseconds for that playback ID. |
| `stopPlayback` | `id` | Stops matching playback and removes its scratch file. |

Voice errors include `BUSY`, `PERMISSION`, `CANCELLED`, and `AUDIO`. Native audio resources are released when the activity stops. Scratch audio left by process termination is removed at native startup.

## Core Dart service API

These are the principal in-process APIs for developers working on the app. `Json` means `Map<String, dynamic>`. Operations can fail validation or storage/network work; callers should await futures and present recoverable errors.

| API | Purpose |
| --- | --- |
| `MeshService(Repository repository)` | Constructs service state and the LAN adapter. |
| `init({bool nativeRadio = true})` | Restores state, initializes identity/radio, and starts periodic maintenance. Tests can disable native radio. |
| `settings({String? name, int? hops, bool? secure, bool? relay, int? staleTimeout})` | Validates/applies preferences, persists them, and announces identity. |
| `sendText(String to, String text)` | Creates, queues, persists, and sends direct or channel text. |
| `trust(String id, bool trusted, {bool block = false})` | Updates approval/blocking; removing approval cancels related queued traffic. |
| `offerFile(String to, String name, Uint8List bytes, {int? voiceDurationMs})` | Creates a file or voice offer for a connected direct recipient. |
| `approveFile(String id, bool accept)` | Accepts or rejects a pending incoming offer. |
| `cancelFile(String id)` | Cancels a transfer and releases buffered transfer bytes. |
| `exportFile(String id)` | Decrypts and rechecks attachment bytes; requires a verified received file, with a special case for the sender's stored voice note. |
| `clearHistory()` | Clears local message/transfer data and attachment files while retaining identity/contacts. |
| `persist()` | Serializes state writes through the encrypted repository. |
| `drain()` | Waits for the current serialized incoming-packet chain, useful in tests. |
| `shutdown()` | Stops maintenance and LAN connections and persists state. |
| `dispose()` | Also initiates native radio cleanup and disposes notifier resources. |
| `LanTransport.host({int port = 3000, bool discoverable = true})` | Starts the embedded relay and optional UDP discovery responder. |
| `LanTransport.connect(String host, int port)` | Validates the local IPv4 endpoint and opens its WebSocket. |
| `LanTransport.discover()` | Returns discovered relay addresses as `ip:port` strings. |
| `LanTransport.stop()` | Closes LAN sockets, discovery, and the embedded server. |

## Storage and security

### Local storage

`Repository.mobile` reads or creates the AES vault key under the secure-storage key `vault-v1`. Application state is serialized as `{schema: 1, state: ...}`, encrypted with AES-256-GCM, written to `state.tmp`, and renamed to `state.v1` in the application-support directory. Writes are serialized.

The state snapshot contains identity private seeds, profile/setup status, contacts and trust, message history, queued packets, retry metadata, seen packet IDs, preferences, and transfer metadata. Private seeds are inside the encrypted vault, rather than stored as plaintext preferences.

Verified received attachments and the sender's retained voice notes use `<transfer-id>.verified` files. Their bytes are encrypted using a self-derived identity key and `stored-file` context. Playback/export decrypts and rechecks size/hash before handing bytes to the native player or share flow.

Recording and playback use disposable private plaintext cache files. Explicit save/share creates a temporary plaintext export under `meshchat-exports`; that export cache is cleared at the next app launch. Another application can retain its own shared copy. Android backup is disabled in the manifest. If protected storage cannot be opened, bootstrap displays an error without automatically resetting existing data.

### Network identity and privacy

Ed25519 signatures authenticate packets against signing-key-derived identity IDs. Contact verification uses SHA-256 over the combined public signing/exchange-key representation, compared on both phones through a trusted channel. Private payloads use X25519, HKDF-SHA256, and AES-256-GCM. Relays can see sender/destination identities, names, timestamps, packet types, and ciphertext sizes even when payloads are encrypted.

The LAN transport uses `ws://`, and cleartext transport is enabled in the Android manifest. Privacy for private payloads comes from application encryption; public broadcasts and explicitly enabled plaintext direct messages remain readable to observers.

The protocol is experimental and has not been independently reviewed. It uses static exchange keys, has no forward secrecy or key-rotation handshake, and keeps a finite seen-ID cache. Discovery does not authenticate a host. An approved relay can drop traffic or ignore forwarding rules. The urgent channel does not contact emergency services.

## Permissions

Permissions are declared in [`AndroidManifest.xml`](../android/app/src/main/AndroidManifest.xml) and requested according to the selected operation. The table reflects the code's Android version branches.

| Operation | Runtime permission behavior |
| --- | --- |
| Record a voice note | `RECORD_AUDIO`, requested at recording start. |
| Wi-Fi Direct on API 33+ | `NEARBY_WIFI_DEVICES`. |
| Wi-Fi Direct on API 31-32 | Requests `ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION` together. |
| Wi-Fi Direct on API 26-30 | `ACCESS_FINE_LOCATION`. |
| BLE scan on API 31+ | `BLUETOOTH_SCAN` and `BLUETOOTH_CONNECT`. |
| BLE scan on API 26-30 | `ACCESS_FINE_LOCATION`. |
| Bluetooth listen on API 31+ | `BLUETOOTH_CONNECT` and `BLUETOOTH_ADVERTISE`. |
| Bluetooth connect on API 31+ | `BLUETOOTH_CONNECT` and `BLUETOOTH_SCAN`. |
| Paired-device lookup / diagnostic BLE connect on API 31+ | `BLUETOOTH_CONNECT`. |
| Classic Bluetooth on API 26-30 | Legacy manifest Bluetooth permissions; no extra runtime request for these Classic operations. |

The manifest also declares normal network/Wi-Fi permissions: `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_STATE`, and `CHANGE_WIFI_MULTICAST_STATE`. `INTERNET` permits socket networking, including local networking; the runtime app does not require an internet service. The file flow uses the system picker rather than requesting broad storage access in the app manifest.

Microphone, Bluetooth, BLE, and Wi-Fi Direct hardware features are optional in the manifest. Permission denial or unsupported radio hardware is reported to the user; LAN remains an available transport where the network permits it.

## Limits and recovery behavior

| Item | Implemented bound / behavior |
| --- | --- |
| Text | 4,096 UTF-8 bytes per message. |
| Packet envelope | 140,000 UTF-8 bytes at protocol validation. |
| Pending queue | 500 packets. |
| Packet lifetime | At most 24 hours; presence announcements use 30 seconds. |
| Message history | Most recent 1,000 entries. |
| Peer cache | 200 entries. |
| Seen-ID cache | Pruned to 5,000 entries during maintenance, and expired IDs removed. |
| LAN host admission | Up to 16 links at the incoming WebSocket upgrade check. |
| WebSocket incoming rate | Over 100 frames per one-second window closes that connection. |
| Serialized inbound processing | At most 64 queued/in-flight service frames. |
| Hop budget | `1-7`, default `3`. |
| Presence/discovery expiry setting | `15-120` seconds, default `45`. |
| Maintenance interval | 5 seconds. |
| Text retries | Backoff up to 60 seconds; at most 600 retry attempts while connected. |
| File size / chunk size | 10 MiB per file; 64 KiB chunks. |
| Outgoing file buffers | At most 2. |
| Incoming offers/receives | At most 3 awaiting approval or receiving. |
| Incoming logical file quota | 50 MiB based on transfer manifest sizes; physical encrypted storage can be larger. |
| Incoming offer record guard | New incoming offers rejected when total transfer records reach 100. |
| Voice duration | At most 60 seconds in UI and manifest validation. |

Offline text remains queued until delivery, expiry, cancellation, or retry exhaustion. Public channel sends do not obtain destination receipts. Partial file chunks and ordinary outgoing file buffers are in memory; transfer metadata survives restart but incomplete work is marked interrupted. There is no checkpoint resume: reselect/reoffer the file and obtain consent again. A stored sent voice note remaining playable does not imply its interrupted transfer resumes automatically.

The app has no foreground service or guarantee of background hosting, transfer, or delivery. Wireless range, throughput, radio interoperability, and recovery under real Android power management require physical-phone measurements.

## Development and verification

### Toolchain

The repository README identifies Flutter `3.41.9` / Dart `3.11.5` as the reference toolchain. `pubspec.yaml` requires Dart `^3.11.5`; the lockfile records Flutter `>=3.38.4`. Android uses minimum API `26`, Flutter-provided compile/target SDK settings, Java/Kotlin JVM target `17`, Gradle wrapper `8.14`, Android Gradle Plugin `8.11.1`, and Kotlin `2.2.21`. The documented Android SDK is `36`; the README permits JDK `17` or `21`.

### Common commands

Run from the project root with Flutter, Java, and the Android SDK configured:

```powershell
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d <device-id>
flutter build apk --debug
flutter build apk --release
```

Flutter APK outputs are under `build/app/outputs/flutter-apk/`. Release builds currently use the development/debug signing configuration in `android/app/build.gradle.kts`; distribution requires a private release signing configuration.

Native permission tests and release lint can be run from `android`:

```powershell
.\gradlew.bat :app:testDebugUnitTest :app:lintRelease
```

[`scripts/build-evaluation.ps1`](../scripts/build-evaluation.ps1) runs Flutter analysis/tests, native tests, release lint, and assembly, then copies the evaluation APK to `dist/MeshChat-evaluation.apk`. It uses the opt-in cached-engine build mode, which requires the matching pinned Flutter engine cache described in the [README](../README.md#optional-release-build-from-the-installed-engine-cache).

### Existing automated coverage

| Test source | Coverage represented by the tests |
| --- | --- |
| [`test/core_test.dart`](../test/core_test.dart) | Packet/signature validation, encryption tampering, safe manifests, encrypted restart, offline text delivery, socket relaying, file consent, reconstruction, and integrity failure. |
| [`test/negative_test.dart`](../test/negative_test.dart) | Forged receipt rejection, protocol/privacy checks, malicious IDs, public-channel duplicate handling, and maximum private-chunk frame sizing. |
| [`test/frontend_review_test.dart`](../test/frontend_review_test.dart) | Frontend flows, real conversation/file behavior, and profile/history persistence. |
| [`test/widget_test.dart`](../test/widget_test.dart) | Main navigation at large text scale. |
| [`test/voice_messages_test.dart`](../test/voice_messages_test.dart) | Voice metadata validation, encrypted local-network transfer/restart, recorder/player UI, and microphone-denial recovery. |
| [`RadioPermissionPolicyTest.kt`](../android/app/src/test/kotlin/org/meshchat/meshchat/RadioPermissionPolicyTest.kt) | Android-version and operation-specific permission policy. |

This table describes test scope, not a new test-run result. Microphone capture, speaker playback, system picker/share interactions, Bluetooth interoperability, Wi-Fi Direct behavior, and background/recovery behavior still need handset verification.

For existing acceptance records, see [`REQUIREMENTS.csv`](../REQUIREMENTS.csv) and [`VALIDATION.txt`](../VALIDATION.txt). Historical validation counts in those records should be interpreted in the context of the build they describe.
