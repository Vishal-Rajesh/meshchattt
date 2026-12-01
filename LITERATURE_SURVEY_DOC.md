# Project Documentation & Literature Survey Reference Guide

**Project Name:** Mesh & GitHub Hub (`GitHub Connect` in `metadata.json`)  
**Primary Domain:** Decentralized Off-Grid LoRa Mesh Communication Architectures, Hybrid Dual-Band File Transfer, and Authenticated GitHub Repository Analysis  
**Reference Repository Studied:** [`andrewdavidmackenzie/meshchat`](https://github.com/andrewdavidmackenzie/meshchat)  

---

## 1. Executive Summary & Problem Statement

### 1.1 What This Project Is
This project is a **full-stack TypeScript/React + Express web application** that serves two tightly integrated purposes:
1. **Interactive Architectural Study & Simulation Hub (`MeshChat Study`):** A structured technical workbench for studying the architecture, packet framing, routing behavior, and ecosystem trade-offs of `andrewdavidmackenzie/meshchat` (a native Rust + Slint LoRa mesh messaging client for Meshtastic and MeshCore), alongside interactive simulations of **multi-hop LoRa routing** and **Zero-Cost Hybrid Dual-Band File Sharing**.
2. **Live GitHub Integration & Repository Explorer (`Connected Repositories`):** A secure, server-proxied GitHub OAuth 2.0 and Personal Access Token (PAT) client that lets users inspect live repository metadata, commits, issues, READMEs, user profiles, and activity timelines—both for the public `meshchat` repository and for a user's own GitHub account.

### 1.2 Core Engineering Problems Addressed
When writing a literature survey around this system, the work addresses four key problems in distributed systems and developer tooling:
1. **Infrastructure-Independent Communication:** Conventional messaging relies on cellular towers, ISPs, and centralized cloud servers. Sub-GHz LoRa mesh networks enable off-grid, zero-cost peer-to-peer communication over 10–30 km, but require specialized protocols to handle low bandwidth and intermittent nodes.
2. **The LoRa Bandwidth & Duty-Cycle Bottleneck:** LoRa's physical layer limits packets to a **237-byte Maximum Transmission Unit (MTU)** and low bitrates (~2.4 kbps), while ISM band regulations enforce strict **1% duty-cycle limits**. Sending multi-megabyte files (e.g., medical PDFs or aerial imagery) over pure LoRa takes hours and violates RF regulations.
3. **Client Resource Overhead:** Browser/Electron-based mesh clients consume 120–250 MB of RAM, whereas native Rust + Slint clients (such as `meshchat`) run in under 35 MB RAM and target resource-constrained edge devices (e.g., Raspberry Pi ARM64).
4. **Secure OAuth 2.0 in Sandboxed Web Previews:** Standard OAuth redirect flows break inside cross-origin `<iframe>` environments and leak client secrets if handled client-side. This project solves that via a backend token-exchange proxy, popup + `postMessage` handshake, and `HttpOnly; Secure; SameSite=None` cookies.

---

## 2. Literature & Domain Background (Technical Concepts Covered)

### 2.1 Studied System: `andrewdavidmackenzie/meshchat`
The application documents and analyzes `meshchat`, a cross-platform native desktop GUI client written in **Rust** and **Slint** that supports both **Meshtastic** and **MeshCore** LoRa radio firmwares.

#### 4-Tier Architectural Stack
| Layer | Component | Implementation / Files in `meshchat` | Responsibility |
| :--- | :--- | :--- | :--- |
| **Layer 1** | Declarative Native UI | `ui/*.slint` (`ui/appwindow.slint`), compiled AOT via `slint_build` in `build.rs` | Renders channel switching, node discovery drawers, unread badges, and dark UI without Chromium/Electron overhead. |
| **Layer 2** | Core State Engine & Dispatcher | `src/main.rs`, `src/state.rs` (Tokio / Crossbeam) | Async event reactor managing known-node caches, channel PSK keys, message persistence, reconnection state machines, and bidirectional UI callbacks. |
| **Layer 3** | Modular Radio Adapter Crates | `src/meshtastic.rs` (`meshtastic-rs`), `src/meshcore.rs` | Abstracts hardware/firmware differences by decoding Meshtastic Protobuf schemas and MeshCore binary packets. |
| **Layer 4** | Physical Radio Hardware | ESP32, nRF52840, SX1262 (LilyGO T-Beam, Heltec V3, RAK Wireless) | Transmits/receives ISM Sub-GHz RF frames; connects to host via Bluetooth Low Energy (BLE GATT) or USB Serial UART (115200 bps). |

- **Build & Distribution:** Compiled natively via Cargo + CI/CD (`.github/workflows/build.yml`) for **macOS** (Apple Silicon & x86_64), **Linux** (Ubuntu/Debian `.deb`/AppImage & Raspberry Pi ARM64), and **Windows** (x86_64).

### 2.2 LoRa Mesh Packet Framing & Protocol Mechanics
- **Operating Frequencies:** License-free ISM bands—433 MHz, 868 MHz (EU), and 915 MHz (US).
- **Packet Structure (Max 237 Bytes MTU):**
  - **Destination (4 Bytes):** Target Node ID or broadcast address (`^all`).
  - **Sender ID (4 Bytes):** Source node hash.
  - **Packet ID (4 Bytes):** Unique identifier used for loop prevention and deduplication.
  - **Flags & Hop Limit (1 Byte):** Time-To-Live (`TTL` 0–7 hops) and `WantAck` bit.
  - **Channel Hash (1 Byte):** Identifies the pre-shared key (PSK) slot.
  - **Encrypted Payload (≤ 223 Bytes):** Encrypted using **AES-256-CTR**.
- **Routing & Reliability Mechanisms:**
  - **Managed Flooding:** Relay nodes rebroadcast incoming packets only if the `Packet ID` is absent from their deduplication cache and `HopLimit > 0`, using randomized backoff timers to reduce RF collisions.
  - **Store-and-Forward:** Router nodes buffer direct messages for sleeping or temporarily unreachable nodes and forward them when the target announces presence.
  - **Auto-Acknowledgment (ACK):** When `want_ack = true`, the receiving node transmits a routing ACK back to confirm delivery.

### 2.3 Zero-Cost Hybrid Dual-Band Mesh Architecture
To overcome LoRa's throughput constraints while maintaining **$0.00 infrastructure/recurring cost** (no cloud servers, SIM cards, or ISPs), the study module models a **Control Plane / Data Plane split**:
1. **Control Plane (Sub-GHz LoRa, 915 MHz):** Broadcasts compact file manifests (filename, size, SHA-256 integrity hash, and encryption metadata) over **10–30 km** to discover peers and negotiate transfer readiness.
2. **Data Plane (Ad-Hoc P2P Wi-Fi / BLE 5.0):** Once peers are within local RF range or bridged via local ad-hoc nodes (802.11s Wi-Fi mesh, ESP-NOW, or WebRTC data channels), they stream **128 KB AES-256-CTR encrypted binary chunks** at **10–54+ Mbps**.

#### Pure LoRa vs. Hybrid Dual-Band Comparison (Modeled in App)
| Sample File | Size | Pure LoRa (200B MTU @ 2.4 kbps) | Hybrid Dual-Band (LoRa + P2P Wi-Fi/BLE) |
| :--- | :--- | :--- | :--- |
| `emergency_route_alpha.gpx` | 1.8 KB | 9 chunks (~4.2 sec) — Feasible | 0.1 sec @ 18.4 Mbps |
| `flood_sensor_telemetry.csv` | 18.4 KB | 92 chunks (~48.2 sec) — Feasible | 0.2 sec @ 24.0 Mbps |
| `field_medical_triage.pdf` | 4.2 MB | 22,020 chunks (~5.8 hours) — **Blocked (1% Duty-Cycle)** | 1.4 sec @ 26.8 Mbps |
| `disaster_aerial_drone.jpg` | 12.8 MB | 67,108 chunks (~17.4 hours) — **Blocked (FCC Limit)** | 3.9 sec @ 32.5 Mbps |

### 2.4 Ecosystem Comparative Matrix (For Literature Survey Tables)
The application includes a direct comparative analysis of decentralized off-grid messaging implementations:

| Client / Project | Tech Stack | Transport Medium | Memory Footprint | Supported Protocols / Firmwares | Off-Grid Capability |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **MeshChat (`andrewdavidmackenzie`)** | Rust + Slint GUI | BLE + USB Serial | **< 35 MB RAM** | Meshtastic + MeshCore | 100% (No Internet) |
| **Meshtastic Web (Official)** | TypeScript + Vue / React | Web Bluetooth / Web Serial | 120–250 MB RAM | Meshtastic only | 100% (Local host) |
| **Briar Project** | Java / Kotlin + Tor / BTP | Bluetooth / Wi-Fi / Tor | ~80 MB RAM | Custom P2P Protocol | 100% (Local P2P) |
| **Berty Messenger** | Go + React Native + WeshNetwork | BLE + IPFS / Libp2p | ~150 MB RAM | IPFS Libp2p Mesh | 100% (BLE Mesh) |

---

## 3. Application System Architecture & Tech Stack

### 3.1 Technology Stack
- **Frontend:** React 19 (`react`, `react-dom`), TypeScript (`~5.8.2`), Tailwind CSS v4 (`@tailwindcss/vite`), `lucide-react` (icons), `motion` (installed for animations).
- **Backend:** Node.js + Express 4 (`express`), `dotenv`, `tsx` (dev runtime), `esbuild` (production server bundling).
- **Build & Tooling:** Vite 6 (`@vitejs/plugin-react`), TypeScript compiler (`tsc --noEmit` for linting).
- **Additional SDK Dependency:** `@google/genai` is listed in `package.json` and `GEMINI_API_KEY` is declared in `.env.example` (with `MAJOR_CAPABILITY_SERVER_SIDE_GEMINI_API` in `metadata.json`), though no active Gemini API endpoints are currently invoked in `server.ts` or `src/`.

### 3.2 High-Level Architecture Flow
```text
┌───────────────────────────────────────────────────────────────────────────┐
│                        Browser / iFrame Client                            │
│  React 19 SPA (src/App.tsx)                                               │
│  ├── MeshChatStudy.tsx (Architecture, Simulators, Live Repo Inspector)    │
│  └── GitHub Dashboard (SetupGuide, UserProfile, RepoList, RepoDetail,     │
│                        ActivityFeed)                                      │
└───────────────────────────────┬───────────────────────────────────────────┘
                                │ Same-Origin Fetch + HttpOnly Cookie (gh_token)
                                ▼
┌───────────────────────────────────────────────────────────────────────────┐
│                  Express Server (server.ts — Port 3000)                   │
│  ├── Dev Mode: Vite Middleware (SPA serving)                              │
│  ├── Prod Mode: Static dist/ + dist/server.cjs                            │
│  ├── OAuth & Auth Routes (/api/auth/*, /auth/callback)                    │
│  └── GitHub Proxy Layer (/api/github/* via proxyGitHubApi)                │
└───────────────────────────────┬───────────────────────────────────────────┘
                                │ HTTPS + Bearer Token (optional for public)
                                ▼
┌───────────────────────────────────────────────────────────────────────────┐
│                      GitHub OAuth & REST API v3                           │
│  • https://github.com/login/oauth/{authorize,access_token}                │
│  • https://api.github.com/{user,user/repos,search,users/:u/events,repos}  │
└───────────────────────────────────────────────────────────────────────────┘
```

### 3.3 Codebase File Inventory
| File Path | Role & Key Responsibilities |
| :--- | :--- |
| `server.ts` | Single-port Express backend: cookie parser, GitHub OAuth 2.0 URL generation & callback exchange, PAT validation, logout, GitHub REST API proxy routes, and Vite dev middleware / production static file serving. |
| `src/App.tsx` | Top-level application state manager: toggles between `mesh-study` and `github-repos` views, polls `/api/auth/status`, listens for OAuth `postMessage` events, handles login/PAT/logout, and renders error toasts. |
| `src/types.ts` | TypeScript interfaces for `GitHubUser`, `GitHubRepo`, `GitHubCommit`, `GitHubIssue`, `GitHubEvent`, and `AuthStatus`. |
| `src/components/Header.tsx` | Sticky glassmorphic top bar + responsive mobile sub-nav switching between *MeshChat Study* and *Connected Repositories*, plus user badge, refresh, and connect/disconnect actions. |
| `src/components/MeshChatStudy.tsx` | Largest module (1,394 lines): contains 6 interactive tabs—*System Architecture & Protocol*, *Interactive Mesh Simulator*, *Zero-Cost File Sharing & Hybrid Mesh*, *Codebase Anatomy*, *Live Repo Inspector*, and *Ecosystem Comparison*. |
| `src/components/SetupGuide.tsx` | Dual-tab onboarding card supporting 1-click GitHub OAuth App setup (with dynamic callback URL copy and env var status check) and Personal Access Token (PAT) entry. |
| `src/components/UserProfile.tsx` | Displays authenticated GitHub avatar, bio, location, company, blog, Twitter link, join date, and 4 metric cards (repos, followers, following, gists). |
| `src/components/RepoList.tsx` | Client-side search, language filter, multi-criteria sort (`pushed_at`, `stargazers_count`, `forks_count`, `name`), and language color badges. |
| `src/components/RepoDetail.tsx` | Detailed repository inspector with copyable `git clone` command and tabs for recent commits, issues, and repository statistics. |
| `src/components/ActivityFeed.tsx` | Live timeline rendering user GitHub events (`PushEvent`, `PullRequestEvent`, `WatchEvent`, `IssuesEvent`, `CreateEvent`, `ForkEvent`). |
| `package.json`, `vite.config.ts`, `tsconfig.json`, `.env.example`, `metadata.json` | Build scripts, Tailwind v4 Vite plugin, TypeScript configuration, environment variable templates, and applet metadata. |

---

## 4. How It Is Implemented (Step-by-Step Methodology)

### 4.1 Full-Stack Server & Build Pipeline (`server.ts` & `package.json`)
- **Unified Origin:** Express listens on `0.0.0.0:3000`. In development (`npm run dev` via `tsx server.ts`), it attaches `vite.createServer({ server: { middlewareMode: true }, appType: 'spa' })` as Express middleware so frontend and API share the same origin.
- **Production Build (`npm run build`):**
  1. `vite build` compiles the React/Tailwind frontend into `dist/`.
  2. `esbuild server.ts --bundle --platform=node --format=cjs --packages=external --sourcemap --outfile=dist/server.cjs` bundles the backend.
  3. `npm start` executes `node dist/server.cjs` with `NODE_ENV=production` serving static assets and SPA fallback routes.

### 4.2 GitHub Authentication (OAuth 2.0 + PAT Fallback)
1. **Session Check (`GET /api/auth/status`):**
   - Reads the `gh_token` cookie via `getCookies(req.headers.cookie)`.
   - If present, validates it live against `https://api.github.com/user`. Expired/invalid tokens automatically clear the cookie (`Max-Age=0`).
   - Returns `{ connected, user, clientIdConfigured, callbackUrl, appUrl }`.
2. **OAuth 2.0 Popup Flow:**
   - Client requests `GET /api/auth/github/url`. The server constructs `https://github.com/login/oauth/authorize` using `GITHUB_CLIENT_ID`, `redirect_uri = ${APP_URL}/auth/callback`, and scopes `read:user repo user:email`.
   - Client opens a `600x700` popup via `window.open(url, 'oauth_github_popup', ...)`.
   - GitHub redirects to `/auth/callback` (also aliased at `/auth/github/callback`).
   - Server exchanges the `code` for an `access_token` via `POST https://github.com/login/oauth/access_token` using `GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET`.
   - Server stores the token in an `HttpOnly; Secure; SameSite=None; Max-Age=2592000` cookie and returns an HTML page that notifies the opener via `window.opener.postMessage({ type: 'OAUTH_AUTH_SUCCESS' }, '*')` before closing.
   - `App.tsx` validates the message origin (`.endsWith('.run.app')`, `'localhost'`, or `window.location.origin`) and refreshes auth state.
3. **Personal Access Token Fallback (`POST /api/auth/token`):**
   - Validates the user-supplied PAT against `https://api.github.com/user` and sets the same `HttpOnly` cookie on success.

### 4.3 GitHub API Proxy Layer (`server.ts`)
All GitHub data requests route through `proxyGitHubApi(endpoint, token?, queryParams)` on the server, attaching `Accept: application/vnd.github.v3+json` and an optional `Authorization: Bearer <token>` header. This allows unauthenticated public queries (e.g., studying `andrewdavidmackenzie/meshchat`) as well as authenticated private repository access:

| Backend Endpoint | Upstream GitHub API Route | Auth Required | Purpose |
| :--- | :--- | :--- | :--- |
| `GET /api/health` | — | No | Health check (`{ status: 'ok' }`) |
| `GET /api/github/user` | `/user` | Yes | Fetch authenticated user profile |
| `GET /api/github/repos` | `/user/repos` | Yes | List user's repos (`sort`, `per_page`, `type`) |
| `GET /api/github/search/repos` | `/search/repositories` | Optional | Search public/accessible repos (`q`, `sort`, `per_page`) |
| `GET /api/github/events` | `/users/:username/events` | Optional | Fetch user activity timeline (up to 20 events) |
| `GET /api/github/repo/:owner/:repo` | `/repos/:owner/:repo` | Optional | Fetch repository metadata (stars, forks, issues, license) |
| `GET /api/github/repo/:owner/:repo/contents/:path(*)?` | `/repos/:owner/:repo/contents/:path` | Optional | Inspect repository directory/file contents |
| `GET /api/github/repo/:owner/:repo/commits` | `/repos/:owner/:repo/commits` | Optional | Fetch latest 15 commits |
| `GET /api/github/repo/:owner/:repo/issues` | `/repos/:owner/:repo/issues` | Optional | Fetch latest 15 issues (`state=all`) |
| `GET /api/github/repo/:owner/:repo/releases` | `/repos/:owner/:repo/releases` | Optional | Fetch latest 10 releases |
| `GET /api/github/repo/:owner/:repo/readme` | `/repos/:owner/:repo/readme` | Optional | Fetch Base64-encoded README |

### 4.4 Interactive Mesh Network Topology Simulator (`MeshChatStudy.tsx`)
- **Topology Graph:** 5 positioned nodes rendered over an SVG link diagram:
  - `Node-A` (*Alpha (You)* — Sender, 94% battery, 12.5 dB SNR, 0 hops)
  - `Node-B` (*Bravo Relay* — Relay, 82% battery, 8.2 dB SNR, 1 hop)
  - `Node-C` (*Charlie Repeater* — Router, 99% battery, 10.4 dB SNR, 1 hop)
  - `Node-D` (*Delta Node* — Relay, 67% battery, 4.8 dB SNR, 2 hops)
  - `Node-E` (*Echo Base* — Receiver, 88% battery, 9.1 dB SNR, 2 hops)
- **Interactive Controls:** Users can click any node to toggle `ONLINE`/`OFFLINE`, edit the message payload, choose `Broadcast (^all)` vs. `Direct (Echo Base)`, and adjust `Hop Limit (TTL)` from `1` to `7`.
- **Execution Logic:** `runPacketSimulation()` creates a `SimulatedPacket` (`PKT-XXXX`), logs packet size (`payload.length + 16B`), advances through timed hop stages (`transmitting` → `relayed` via `Node-B`/`Node-C` → `delivered` at `Node-E`), and demonstrates failure modes (`[FAIL]` when all first-hop relays are offline, or `[TIMEOUT]` Store-and-Forward queueing when `Node-E` is offline).

### 4.5 Zero-Cost Hybrid Dual-Band File Transfer Simulator (`MeshChatStudy.tsx`)
- **Payload Profiles:** `.gpx` (1.8 KB), `.csv` (18.4 KB), `.pdf` (4.2 MB), and `.jpg` (12.8 MB).
- **Simulation Logic (`startFileTransferSimulation`):**
  - In **Pure Sub-GHz LoRa Mode**, transfers larger than small telemetry files (`practicalPureLora: false` for `.pdf` and `.jpg`) are immediately blocked with a `[DUTY_CYCLE_ERROR]` explaining the 1% ISM regulatory violation. Small files stream sequentially at `0.0024 Mbps` (2.4 kbps).
  - In **Hybrid Dual-Band Mode**, the simulator logs a LoRa Control Plane manifest/SHA-256 handshake followed by high-speed AES-256-CTR Data Plane streaming across a **24-block visual chunk reassembly matrix** (`#0`–`#23`) at 18.4–32.5 Mbps with `$0.00` operational cost.

---

## 5. Security & Architectural Highlights

1. **Zero Client-Side Secret Exposure:** `GITHUB_CLIENT_SECRET` never leaves `server.ts`. Token exchange happens strictly server-to-server.
2. **Iframe-Compatible Cookie Security:** Access tokens are stored in `HttpOnly` cookies (inaccessible to client-side `document.cookie` XSS vectors) with `Secure` and `SameSite=None` attributes so the app functions inside embedded cloud preview iframes.
3. **Origin-Checked `postMessage`:** The OAuth popup listener in `App.tsx` verifies `event.origin` against `.run.app`, `localhost`, or `window.location.origin` before acting on `OAUTH_AUTH_SUCCESS`.
4. **Graceful Unauthenticated Mode:** Because `proxyGitHubApi` only attaches an `Authorization` header when a token exists, the *MeshChat Study* tab can inspect public GitHub data for `andrewdavidmackenzie/meshchat` immediately without requiring login (subject to GitHub's unauthenticated rate limit).

---

## 6. Known Limitations & Future Research Directions
*(Ideal material for the "Research Gaps & Future Work" section of a literature survey)*

1. **Simulated vs. Physical RF Layer:** Both the mesh topology simulator and the dual-band file transfer engine are deterministic frontend behavioral models rather than live hardware integrations; future work could connect real LoRa transceivers via **Web Bluetooth** or **Web Serial** APIs.
2. **Dynamic Pathfinding & SNR Attenuation:** The topology simulator uses a fixed 5-node graph (`Node-A` to `Node-E`); extending it to arbitrary user-editable graphs with Dijkstra/flooding collision models and dynamic link-budget (Friis transmission equation / RSSI-SNR) math would deepen empirical evaluation.
3. **Unauthenticated GitHub Rate Limits:** Public inspection of `andrewdavidmackenzie/meshchat` without signing in shares GitHub's 60 requests/hour unauthenticated IP quota.
4. **Unused AI Capability Scaffold:** `@google/genai` is present in `package.json` and `GEMINI_API_KEY` is listed in `.env.example`, enabling future extensions such as automated commit/issue summarization or AI-assisted protocol Q&A.
5. **Minor Polish Opportunities:** `index.html` retains the placeholder title `<title>My Google AI Studio App</title>`, and `MeshChatStudy.tsx` fetches `readme` state without rendering the decoded README markdown in the *Live Repo Inspector* tab.

---

## 7. Suggested Literature Survey Outline (Ready to Use)

If you are writing a formal academic or engineering literature survey based on this project, you can structure your paper as follows:

1. **Title Idea:** *A Comparative Survey of Decentralized Off-Grid LoRa Mesh Messaging Architectures and Hybrid Dual-Band File Transfer Systems*
2. **Abstract:** Summarize the need for zero-infrastructure communication in disaster recovery/remote operations, the bandwidth limitations of Sub-GHz LoRa, the efficiency of native Rust + Slint clients (`meshchat`), and the proposed Control/Data-plane hybrid architecture demonstrated in this interactive web workbench.
3. **Introduction & Motivation:** Discuss cellular/internet fragility, ISM band availability, and why existing mobile/web mesh apps face memory or throughput bottlenecks.
4. **Background on LoRa & Mesh Protocols:** Cover CSS modulation basics, 237-byte MTU framing, AES-256-CTR encryption, Managed Flooding, Store-and-Forward, and 1% duty-cycle constraints (Section 2.2 above).
5. **Survey & Comparison of Existing Systems:** Compare `andrewdavidmackenzie/meshchat` (Rust/Slint, Meshtastic + MeshCore), Official Meshtastic Web, Briar Project (Tor/BTP), and Berty (BLE/IPFS/Libp2p) using the matrix in Section 2.4.
6. **Hybrid Dual-Band Architecture & Implementation Methodology:** Present the Control Plane (LoRa) + Data Plane (802.11s Wi-Fi / BLE 5.0) design and detail how this project models, simulates, and inspects live repository evolution via its React + Express + GitHub OAuth 2.0 full-stack pipeline (Sections 3 & 4).
7. **Evaluation, Limitations & Future Scope:** Discuss simulation metrics, duty-cycle blocking on multi-megabyte files, hardware-in-the-loop (Web Serial/BLE) integration, and future empirical RF testing (Section 6).
8. **Keywords for Academic Search:** `LoRa Mesh Networking`, `Meshtastic`, `MeshCore`, `Delay-Tolerant Networking (DTN)`, `Store-and-Forward`, `Managed Flooding`, `Dual-Band Hybrid Mesh`, `802.11s`, `Rust Slint Embedded UI`, `Off-Grid Emergency Communication`.
