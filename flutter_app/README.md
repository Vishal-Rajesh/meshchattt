# MeshChat Android

Flutter Android implementation of `../MeshChat_Mobile_TRD_FRD_SRS.pdf` (baseline v1.0, 3 December 2026). Runtime messaging is entirely local; no cloud, account service, Node backend, or browser simulator is used.

## Run

Requirements: Flutter 3.41.9 / Dart 3.11.5, JDK 17 or 21, Android SDK 36, Android API 26+ phone. Commit `pubspec.lock` to retain the resolved dependencies. Gradle wrapper 8.14, AGP 8.11.1, Kotlin 2.2.21 are pinned.

```powershell
cd D:\meshchat\flutter_app
flutter pub get
flutter analyze
flutter test
flutter run -d emulator-5554
flutter build apk --debug
flutter build apk --release
```

Debug APK: `build/app/outputs/flutter-apk/app-debug.apk`. Android package ID: `org.meshchat.meshchat`. Release builds currently use the local development signing key for evaluation; configure your own private signing key before distributing through an app store. Do not commit keys or `local.properties`.

If a shared Flutter SDK has stale Kotlin incremental output, rebuild its included plugin without the incremental cache:

```powershell
cd android
.\gradlew.bat assembleDebug --no-build-cache '-Pkotlin.incremental=false'
```

## Download a GitHub-built APK

Every push to `main`, or manual run of **Build MeshChat APK** in GitHub Actions,
checks the app and builds an optimized APK using Flutter 3.41.9 and Java 17.
Download `MeshChat.apk` from the latest
[GitHub release](https://github.com/Vishal-Rajesh/meshchattt/releases/latest).
Each release includes `APK_SHA256.txt`; the workflow also keeps a `MeshChat-APK`
artifact for 30 days.

These are development-signed evaluation builds, not app-store releases.
Their signing key can differ from an installed local or earlier CI build;
Android may require uninstalling that build first, which deletes its saved
identity and history. There is currently no identity backup/restore feature.

## Frontend UI

The light theme uses a white background, dark readable text, soft neutral surfaces
and solid green accents. There are no gradients, ambient glows or glass effects.
The five-tab structure is retained. User-facing tabs are
Chat, Nearby, Connect, Files and Settings. App entry and tab changes use short
fade-and-slide transitions without artificial loading delays. Transitions
respect the device's reduced-motion setting. First launch opens a name-entry
screen with a user-icon avatar and live name preview. Once saved, later launches
open the inbox directly without asking for a name again. Names can still be
changed through Settings; saved identity and history are retained.

- Direct Messages starts empty and contains only real conversations, sorted by
  the latest text, voice note or file exchange. Offline conversations remain
  visible. Newly discovered people live in Nearby until a conversation begins.
  Start a conversation opens Nearby, or Connect when no people are known yet.
- Broadcast defaults to Everyone nearby. The existing channel identifiers stay
  unchanged; additional channels are available under the channel selector with
  understandable display names (Group updates and Urgent updates).
- Files starts empty and supports real recipient selection, device file previews,
  transfer status and received-file save/share actions. The broadcast paperclip
  opens this flow with an explanation that files go to one direct recipient,
  not the public channel. With no connected recipients it offers Find people
  nearby. Existing consent and transfer limits still apply.
- Connection details, file hashes and advanced settings are expandable, keeping
  the main screens focused on everyday tasks.
- In a direct conversation, tap the microphone beside the empty composer, then
  Start recording. Stop to review and listen, then Send voice message or Discard.
  Notes are capped at 60 seconds and use AAC/M4A. Android asks for microphone
  access only when recording starts. Leaving the app cancels an active recording.
- Real voice notes use the existing connected, approved direct-file transport.
  Recipients accept or decline inline; playback is available only after byte/hash
  verification. Sent and received audio is stored encrypted and remains playable
  after restart. Playback uses disposable private cache cleared on stop or launch.

No sample contacts, seeded messages, sample files or simulated transfers are
created in the app. Shared UI data types live in `lib/ui/chat_models.dart`;
messaging and file actions use the real service callbacks.
Voice notes add optional validated metadata to the existing file manifest; no new
network transport, Bluetooth flow or routing behavior is introduced.

Frontend checks are in `test/frontend_review_test.dart` and
`test/widget_test.dart`. Voice-flow, permission-error and encrypted local-network
transfer/restart checks are in `test/voice_messages_test.dart`. Actual microphone,
speaker, file-picker and share-sheet behavior still needs
handset verification. Documentation below uses legacy Nodes/Radio labels;
these correspond to the Nearby/Connect tabs in the current interface.

## Connect two phones

1. Install on both phones. Choose local display names on first launch.
2. Enable a hotspot using Android settings and connect the second phone to it, or connect both to a common LAN. Internet and mobile data may stay off.
3. On one phone open **Radio > Start relay**. The screen lists local IP addresses, using port 3000.
4. On the other phone choose **Discover relays**, or enter the host's local IPv4 address and port. Broadcast discovery can be blocked by access point isolation; manual connection still needs IP reachability.
5. Public `#LongFast`, `#Emergency`, and `#FieldOps` channels work immediately. Channels are explicitly unencrypted. `#Emergency` has no emergency service integration.
6. For private messages, open **Nodes > Verify identity** on both phones. Compare the combined fingerprints in person, approving each contact only when the other phone's fingerprint matches. Private messages require reciprocal approval.
7. Select the contact in Chat. A message remains unconfirmed until the intended recipient sends its signed receipt. Relay acceptance has a separate label. Offline messages queue on-device and retry after a local link returns.
8. In a direct conversation use the paperclip. The receiver must accept in Files. Only a file with matching size and SHA-256 can be exported.

## Bluetooth and Wi-Fi Direct

Bluetooth text transport uses Android's secure RFCOMM sockets. Pair phones in Android settings, start **Listen for peers** on the receiver, and connect through **Paired phones**. Multiple links support application forwarding when **Participate as a relay** is enabled. Approve identities at the relay. Packet IDs, expiry, incoming-link exclusion, and a hop budget limit forwarding. BLE scanning and a temporary GATT radio connection are separate diagnostics; no BLE MeshChat GATT payload service is advertised.

For Wi-Fi Direct, create a group on one phone, discover devices from the other, and connect. The group owner starts the embedded local relay. The client attempts the group-owner address; if startup races, manually connect to that address once hosting is ready. Unsupported hardware and permission failures are shown with hotspot/LAN fallback. Android can require Location services for discovery.

Permissions are requested for the selected radio operation. Wi-Fi Direct uses Nearby Wi-Fi on Android 13+; Android 12 requests coarse and fine location together. Bluetooth uses connect, scan, or advertise permissions as needed. Permission denial and revocation produce operation errors without disabling LAN transport. Six native unit tests cover the permission policy across Android versions; physical permission-dialog and radio behavior still need handset testing.

Keep the application open while hosting or transferring. There is no foreground service or guarantee of background availability. Physical radio compatibility, absence of a direct A-C link, and offline performance must be measured on actual phones; socket tests and the emulator do not establish radio release gates.

## Design and bounds

- `lib/core/protocol.dart`: versioned signed envelopes, validation, identity, encryption, file contracts.
- `lib/core/mesh_service.dart`: messages, presence, trust, queues, bounded forwarding, transfer consent and verification.
- `lib/core/repository.dart`: schema-v1 encrypted atomic file snapshots. The vault key uses Android Keystore through flutter_secure_storage. Long-term identity secrets are only in this encrypted vault.
- `lib/transport/lan.dart`: embedded WebSocket server/client (`/ws`), heartbeat, local endpoint validation, UDP discovery on 45454 (`MESHCHAT_DISCOVER` / `MESHCHAT_RELAY:3000`).
- `lib/transport/radio.dart` and Android `MainActivity.kt`: native Bluetooth, BLE and Wi-Fi Direct adapters.
- `lib/main.dart`: onboarding, Chat, Nodes, Radio, Files, Settings.

Limits: 4,096 UTF-8 text bytes; 500 queued packets; 24-hour lifetime; 1,000 history entries; 200 peer entries; 5,000 seen IDs; 16 LAN sockets; hop budget 1-7 (default 3); 10 MiB/file; 64 KiB chunks; at most two outgoing buffers, three accepted/offered incoming transfers; 50 MiB received-file quota; 100 transfer records; 140,000-byte envelope. Private chunks include Base64 inside AES-GCM and therefore need a larger frame than the raw chunk. File input is bounded before buffering. Chunk acknowledgements pace the sender. Expired records are pruned. Text retry intervals back off up to 60 seconds, with a maximum of 600 attempts while connected. Stale peers become offline after a configurable 15–120 seconds (default 45). Discovery runs three one-second attempts; results expire at the configured discovery timeout.

Received files stay encrypted until an explicit verified export. Temporary export copies are cleared on next app launch; receiving apps can retain their own copies. Incomplete transfers restart with new consent and a new manifest; checkpoint resume is deliberately unavailable. Clear history removes local history, queues and received files but retains identity and contact trust. It cannot erase remote copies.

## Security status

Ed25519 signatures bind each origin to its SHA-256 signing-key ID and cover the immutable envelope. Private payloads use X25519, HKDF-SHA256 and AES-256-GCM with random 96-bit nonces, per-peer keys, authenticated sender/recipient/type context and signed exchange keys. Explicit combined-fingerprint verification is required; changed exchange keys remove trust. Intermediaries see routing metadata and ciphertext for private payloads. Signatures protect receipts. Public channels and explicitly enabled plaintext prototype DMs remain readable to local observers.

This is an experimental protocol implementation using maintained primitives, not an independently reviewed secure messaging protocol. It has static identity exchange keys, no forward secrecy or key-rotation handshake, and a finite seen-ID cache. Discovery does not authenticate a host. A malicious approved relay can drop packets or ignore hop rules. Independent security design review and physical tamper/replay tests remain required by G4. Do not use this as a production emergency service.

## Verification

`test/core_test.dart` runs protocol-negative tests, encryption tamper tests, encrypted persistence/restart, offline private delivery with signed destination receipts, duplicate suppression, three-node real WebSocket relaying, file rejection, exact multi-chunk binary reconstruction, and corrupted-file rejection. `test/widget_test.dart` navigates all five main screens at 150% text scaling. See `REQUIREMENTS.csv` for implementation coverage and physical-device acceptance work.

The delivered optimized APK passed 16 Flutter tests, six native permission tests, Flutter analysis, full Android release lint (zero errors, three non-blocking resource warnings), and release assembly with R8 optimization. It installed and cold-launched on the Android 16 emulator, restored saved history, and received a signed channel message through its embedded relay. Reports and remaining acceptance work are recorded in `VALIDATION.txt`.

The PDF release gates remain evidence-based: G1 needs two physical phones; G2 needs physical recovery tests in addition to automated logic; G3 needs three-phone Bluetooth and Wi-Fi Direct interoperability; G4 needs independent security review; G5 requires the experimental measurements and project sign-off. No range, goodput, delivery-ratio or security-review result is invented.

Primary API references: https://developer.android.com/develop/connectivity/wifi/wifip2p and https://pub.dev/documentation/cryptography/latest/.

## Optional release build from the installed engine cache

If native engine Maven downloads stall, the release engine libraries already cached by the pinned Flutter SDK can be packaged directly:

```powershell
cd android
.\gradlew.bat :app:assembleRelease '-Pkotlin.incremental=false' '-PmeshchatOfflineEngine=true'
```

This opt-in mode checks the SDK engine stamp against `42d3d75a56efe1a2e9902f52dc8006099c45d937`, extracts only `libflutter.so` for the three ABIs from the SDK's cached release archives, and keeps the ordinary Flutter Maven embedding and all Android checks. It adds no machine-specific paths or alternate engine binaries. Standard builds remain unchanged. Native plugins use the root AGP/Kotlin versions to avoid redundant toolchain downloads.

For a device-hosted relay smoke test, start the relay on the emulator, run `adb forward tcp:13000 tcp:3000`, and execute `node scripts/emulator-probe.cjs` with Node 24. The probe verifies the Android host signature and sends a signed public channel message. Check Chat for `Android relay smoke test passed.` This verifies an emulator socket workflow; it does not establish physical wireless interoperability.

The installable evaluation artifact is `dist/MeshChat-evaluation.apk`. To reproduce it, run `scripts/build-evaluation.ps1` from PowerShell. It runs Flutter analysis and tests, native unit tests, full Android release lint, and optimized release assembly using development signing and the exact cached SDK engine. No lint or annotation tasks are excluded, and shrinking remains enabled. `dist/APK_SHA256.txt` records the APK hash. Physical radio acceptance and independent security review remain pending; see `VALIDATION.txt`.

If the large Google Maven lint-tool downloads stall, `node scripts/cache-lint-artifacts.cjs` uses bounded range requests and verifies the official artifact sizes and published checksums before populating the local Gradle cache. Run Gradle online once afterward so it can register repository metadata. This helper changes no project dependencies or lint checks. Windows builds also normalize machine-local SDK path escaping before lint runs; `local.properties` stays untracked.
