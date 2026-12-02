import React, { useState, useEffect } from 'react';
import {
  Radio,
  Wifi,
  Layers,
  Cpu,
  GitBranch,
  ExternalLink,
  Download,
  Shield,
  Zap,
  Terminal,
  Activity,
  Send,
  RefreshCw,
  Search,
  BookOpen,
  Boxes,
  Code2,
  CheckCircle2,
  AlertTriangle,
  Play,
  RotateCcw,
  Sliders,
  ChevronRight,
  Compass,
  FileCode,
  HardDrive,
  Share2,
  Eye,
  MessageSquare,
  Sparkles,
} from 'lucide-react';
import { GitHubRepo, GitHubCommit, GitHubIssue } from '../types';

interface MeshNode {
  id: string;
  name: string;
  role: 'sender' | 'relay' | 'router' | 'receiver' | 'observer';
  battery: number;
  snr: number; // dB
  hopsAway: number;
  online: boolean;
  x: number;
  y: number;
}

interface SimulatedPacket {
  id: string;
  sender: string;
  target: string; // 'broadcast' or specific node
  payload: string;
  hopLimit: number;
  currentHop: number;
  visitedNodes: string[];
  status: 'transmitting' | 'relayed' | 'delivered' | 'dropped';
  timestamp: number;
}

interface MeshChatStudyProps {
  authToken?: string | null;
}

const MESH_ADJACENCY: Record<string, string[]> = {
  'Node-A': ['Node-B', 'Node-C'],
  'Node-B': ['Node-A', 'Node-D'],
  'Node-C': ['Node-A', 'Node-D', 'Node-E'],
  'Node-D': ['Node-B', 'Node-C', 'Node-E'],
  'Node-E': ['Node-C', 'Node-D'],
};

export const MeshChatStudy: React.FC<MeshChatStudyProps> = ({ authToken }) => {
  const [activeSection, setActiveSection] = useState<'architecture' | 'simulator' | 'file-sharing' | 'codebase' | 'live-repo' | 'comparison'>('architecture');
  const [repoData, setRepoData] = useState<GitHubRepo | null>(null);
  const [commits, setCommits] = useState<GitHubCommit[]>([]);
  const [issues, setIssues] = useState<GitHubIssue[]>([]);
  const [readme, setReadme] = useState<string | null>(null);
  const [loadingRepo, setLoadingRepo] = useState(false);
  const [repoError, setRepoError] = useState<string | null>(null);

  // Hybrid File Sharing Simulator State
  const [selectedFileType, setSelectedFileType] = useState<'gpx' | 'csv' | 'pdf' | 'img'>('pdf');
  const [fileTransferMode, setFileTransferMode] = useState<'hybrid' | 'pure-lora'>('hybrid');
  const [transferProgress, setTransferProgress] = useState(0);
  const [isTransferring, setIsTransferring] = useState(false);
  const [transferSpeedMbps, setTransferSpeedMbps] = useState(0);
  const [transferLogs, setTransferLogs] = useState<string[]>([
    '[INIT] Hybrid Dual-Band Storage Engine initialized.',
    '[READY] Control Plane linked via Sub-GHz LoRa (915 MHz). High-Speed Data Plane linked via P2P Local Wi-Fi (802.11s) & BLE 5.0.',
    '[COST] Infrastructure, Server & Data Cost: $0.00 (100% Off-Grid Peer-to-Peer).',
  ]);
  const [receivedChunks, setReceivedChunks] = useState<number[]>([]);
  const transferTimerRef = React.useRef<number | null>(null);
  const simTimersRef = React.useRef<number[]>([]);

  // Mesh simulator state
  const [simMessage, setSimMessage] = useState('Hello Mesh! Radio check from Node-A');
  const [simTarget, setSimTarget] = useState<'broadcast' | 'Node-E'>('broadcast');
  const [hopLimit, setHopLimit] = useState(3);
  const [simSpeed, setSimSpeed] = useState(1);
  const [packets, setPackets] = useState<SimulatedPacket[]>([]);
  const [activePacket, setActivePacket] = useState<SimulatedPacket | null>(null);
  const [simLogs, setSimLogs] = useState<string[]>([
    '[INIT] Mesh Network topology initialized on 915 MHz (US) / 868 MHz (EU) LoRa band.',
    '[READY] 5 Nodes discovered via Bluetooth Low Energy (BLE) & LoRa carrier sense.',
  ]);

  const [nodes, setNodes] = useState<MeshNode[]>([
    { id: 'Node-A', name: 'Alpha (You)', role: 'sender', battery: 94, snr: 12.5, hopsAway: 0, online: true, x: 15, y: 50 },
    { id: 'Node-B', name: 'Bravo Relay', role: 'relay', battery: 82, snr: 8.2, hopsAway: 1, online: true, x: 38, y: 25 },
    { id: 'Node-C', name: 'Charlie Repeater', role: 'router', battery: 99, snr: 10.4, hopsAway: 1, online: true, x: 42, y: 75 },
    { id: 'Node-D', name: 'Delta Node', role: 'relay', battery: 67, snr: 4.8, hopsAway: 2, online: true, x: 68, y: 35 },
    { id: 'Node-E', name: 'Echo Base', role: 'receiver', battery: 88, snr: 9.1, hopsAway: 2, online: true, x: 88, y: 55 },
  ]);
  const nodesRef = React.useRef(nodes);

  useEffect(() => {
    nodesRef.current = nodes;
  }, [nodes]);

  useEffect(() => {
    return () => {
      if (transferTimerRef.current) clearInterval(transferTimerRef.current);
      simTimersRef.current.forEach((t) => clearTimeout(t));
    };
  }, []);

  useEffect(() => {
    fetchMeshChatRepo();
  }, [authToken]);

  const fetchMeshChatRepo = async () => {
    setLoadingRepo(true);
    setRepoError(null);
    const headers = authToken ? { Authorization: `Bearer ${authToken}` } : undefined;
    try {
      const [repoRes, commitsRes, issuesRes, readmeRes] = await Promise.allSettled([
        fetch('/api/github/repo/andrewdavidmackenzie/meshchat', { headers }),
        fetch('/api/github/repo/andrewdavidmackenzie/meshchat/commits', { headers }),
        fetch('/api/github/repo/andrewdavidmackenzie/meshchat/issues', { headers }),
        fetch('/api/github/repo/andrewdavidmackenzie/meshchat/readme', { headers }),
      ]);

      const checkError = async (res: PromiseSettledResult<Response>) => {
        if (res.status === 'fulfilled' && !res.value.ok) {
          const err = await res.value.json().catch(() => ({}));
          return err.error || `GitHub API returned ${res.value.status}`;
        }
        return null;
      };

      if (repoRes.status === 'fulfilled' && repoRes.value.ok) {
        setRepoData(await repoRes.value.json());
      } else {
        const msg = await checkError(repoRes);
        if (msg) setRepoError(msg);
      }
      if (commitsRes.status === 'fulfilled' && commitsRes.value.ok) {
        setCommits(await commitsRes.value.json());
      } else {
        const msg = await checkError(commitsRes);
        if (msg) setRepoError((prev) => prev || msg);
      }
      if (issuesRes.status === 'fulfilled' && issuesRes.value.ok) {
        setIssues(await issuesRes.value.json());
      }
      if (readmeRes.status === 'fulfilled' && readmeRes.value.ok) {
        const readmeData = await readmeRes.value.json();
        if (readmeData.content) {
          try {
            setReadme(atob(readmeData.content.replace(/\s/g, '')));
          } catch {
            setReadme(readmeData.content);
          }
        }
      }
    } catch (err: any) {
      setRepoError(err?.message || 'Failed to fetch MeshChat repository details.');
    } finally {
      setLoadingRepo(false);
    }
  };

  const toggleNodeStatus = (nodeId: string) => {
    setNodes((prev) => {
      const next = prev.map((n) => (n.id === nodeId ? { ...n, online: !n.online } : n));
      const updated = next.find((n) => n.id === nodeId);
      setSimLogs((logs) => [
        `[TOPOLOGY] Node ${nodeId} status changed to ${updated?.online ? 'ONLINE' : 'OFFLINE'}`,
        ...logs.slice(0, 15),
      ]);
      return next;
    });
  };

  const runPacketSimulation = () => {
    simTimersRef.current.forEach((t) => clearTimeout(t));
    simTimersRef.current = [];

    const currentNodes = nodesRef.current;
    const senderOnline = currentNodes.find((n) => n.id === 'Node-A')?.online;

    const newPacket: SimulatedPacket = {
      id: `PKT-${Math.floor(1000 + Math.random() * 9000)}`,
      sender: 'Node-A',
      target: simTarget,
      payload: simMessage,
      hopLimit,
      currentHop: 0,
      visitedNodes: ['Node-A'],
      status: 'transmitting',
      timestamp: Date.now(),
    };

    if (!senderOnline) {
      setPackets((prev) => [{ ...newPacket, status: 'dropped' }, ...prev.slice(0, 8)]);
      setActivePacket({ ...newPacket, status: 'dropped' });
      setSimLogs((prev) => [
        `[FAIL] ${newPacket.id} aborted: Source Node-A is currently OFFLINE.`,
        ...prev.slice(0, 15),
      ]);
      return;
    }

    setPackets((prev) => [newPacket, ...prev.slice(0, 8)]);
    setActivePacket(newPacket);

    setSimLogs((prev) => [
      `[TX] Transmitted ${newPacket.id} (${simTarget === 'broadcast' ? 'BROADCAST' : 'DM to Echo'}) • HopLimit: ${hopLimit} • Size: ${simMessage.length + 16}B`,
      ...prev.slice(0, 15),
    ]);

    // BFS over actual online nodes respecting hopLimit (TTL)
    const isOnline = (id: string) => Boolean(nodesRef.current.find((n) => n.id === id)?.online);

    const t1 = window.setTimeout(() => {
      const hop1Relays = MESH_ADJACENCY['Node-A'].filter(isOnline);

      if (hop1Relays.length === 0) {
        setSimLogs((prev) => [
          `[FAIL] ${newPacket.id} dropped: No online relay nodes in transmission radius of Node-A!`,
          ...prev.slice(0, 15),
        ]);
        setActivePacket((p) => (p ? { ...p, status: 'dropped' } : null));
        return;
      }

      setSimLogs((prev) => [
        `[RELAY] Hop 1: Packet received & repeated by [${hop1Relays.join(', ')}] (SNR: +9.4dB, Deduplication ID validated)`,
        ...prev.slice(0, 15),
      ]);
      setActivePacket((p) =>
        p
          ? {
              ...p,
              currentHop: 1,
              visitedNodes: [...p.visitedNodes, ...hop1Relays],
              status: 'relayed',
            }
          : null
      );

      if (hopLimit < 2) {
        setSimLogs((prev) => [
          `[TTL_EXPIRED] ${newPacket.id} stopped after Hop 1 (HopLimit = ${hopLimit}). Echo Base requires >= 2 hops.`,
          ...prev.slice(0, 15),
        ]);
        setActivePacket((p) => (p ? { ...p, status: simTarget === 'broadcast' ? 'delivered' : 'dropped' } : null));
        return;
      }

      const t2 = window.setTimeout(() => {
        // Compute shortest path depth from Node-A using online neighbors up to hopLimit
        const dist = new Map<string, number>([['Node-A', 0]]);
        const queue: string[] = ['Node-A'];
        while (queue.length > 0) {
          const curr = queue.shift()!;
          const d = dist.get(curr)!;
          if (d >= hopLimit) continue;
          for (const next of MESH_ADJACENCY[curr] || []) {
            if (isOnline(next) && !dist.has(next)) {
              dist.set(next, d + 1);
              queue.push(next);
            }
          }
        }

        const echoDist = dist.get('Node-E');
        const reached = Array.from(dist.keys());

        if (echoDist !== undefined && echoDist <= hopLimit) {
          setSimLogs((prev) => [
            `[ACK] ${newPacket.id} delivered to Echo Base (Node-E) in ${echoDist} hops! Auto-ACK confirmed.`,
            ...prev.slice(0, 15),
          ]);
          setActivePacket((p) =>
            p
              ? {
                  ...p,
                  currentHop: echoDist,
                  visitedNodes: reached,
                  status: 'delivered',
                }
              : null
          );
        } else {
          setSimLogs((prev) => [
            `[TIMEOUT] Target Node-E unreachable within ${hopLimit} hops. Stored in relay queue (Store-and-Forward mode).`,
            ...prev.slice(0, 15),
          ]);
          setActivePacket((p) =>
            p ? { ...p, visitedNodes: reached, status: 'dropped' } : null
          );
        }
      }, 1100 / simSpeed);
      simTimersRef.current.push(t2);
    }, 900 / simSpeed);
    simTimersRef.current.push(t1);
  };

  const fileConfigs = {
    gpx: {
      name: 'emergency_route_alpha.gpx',
      size: '1.8 KB',
      sizeBytes: 1840,
      label: 'GPS Waypoints & Evacuation Route',
      pureLoraChunks: 9,
      pureLoraTime: '4.2 seconds',
      hybridTime: '0.1 seconds (Instant)',
      hybridSpeed: '18.4 Mbps (P2P Wi-Fi/BLE)',
      cost: '$0.00',
      practicalPureLora: true,
    },
    csv: {
      name: 'flood_sensor_telemetry.csv',
      size: '18.4 KB',
      sizeBytes: 18400,
      label: 'Flood Sensor & Weather Logs',
      pureLoraChunks: 92,
      pureLoraTime: '48.2 seconds',
      hybridTime: '0.2 seconds (Instant)',
      hybridSpeed: '24.0 Mbps (P2P Wi-Fi)',
      cost: '$0.00',
      practicalPureLora: true,
    },
    pdf: {
      name: 'field_medical_triage.pdf',
      size: '4.2 MB',
      sizeBytes: 4404019,
      label: 'Emergency Medical Field Manual (PDF)',
      pureLoraChunks: 22020,
      pureLoraTime: '5.8 Hours (RF Duty-Cycle Blocked)',
      hybridTime: '1.4 seconds',
      hybridSpeed: '26.8 Mbps (Direct Wi-Fi 802.11s)',
      cost: '$0.00',
      practicalPureLora: false,
    },
    img: {
      name: 'disaster_aerial_drone.jpg',
      size: '12.8 MB',
      sizeBytes: 13421772,
      label: '1080p Drone Reconnaissance Photo',
      pureLoraChunks: 67108,
      pureLoraTime: '17.4 Hours (Violates FCC Duty Limit)',
      hybridTime: '3.9 seconds',
      hybridSpeed: '32.5 Mbps (Direct 5GHz Mesh)',
      cost: '$0.00',
      practicalPureLora: false,
    },
  };

  const stopFileTransferSimulation = () => {
    if (transferTimerRef.current) {
      clearInterval(transferTimerRef.current);
      transferTimerRef.current = null;
    }
    setIsTransferring(false);
  };

  const startFileTransferSimulation = () => {
    if (isTransferring) return;
    stopFileTransferSimulation();
    const cfg = fileConfigs[selectedFileType];
    setIsTransferring(true);
    setTransferProgress(0);
    setReceivedChunks([]);

    if (fileTransferMode === 'pure-lora') {
      if (!cfg.practicalPureLora) {
        setTransferLogs((prev) => [
          `[BLOCKED] Transfer of ${cfg.name} (${cfg.size}) failed on Pure LoRa!`,
          `[DUTY_CYCLE_ERROR] Requires ${cfg.pureLoraChunks} sequential 200B packets (~${cfg.pureLoraTime}). Exceeds 1% ISM radio duty-cycle regulations. Switch to Hybrid Dual-Band Mode.`,
          ...prev.slice(0, 15),
        ]);
        setIsTransferring(false);
        return;
      }

      setTransferLogs((prev) => [
        `[LORA_TX] Slicing ${cfg.name} into ${cfg.pureLoraChunks} LoRa MTU chunks (200B each + CRC32)...`,
        `[LORA_RADIO] Transmitting over Sub-GHz 915 MHz RF at 2.4 kbps (Zero Internet / $0.00 Cost)...`,
        ...prev.slice(0, 15),
      ]);

      let chunk = 0;
      const total = cfg.pureLoraChunks;
      transferTimerRef.current = window.setInterval(() => {
        chunk++;
        const scaledBlock = Math.min(24, Math.ceil((chunk / total) * 24));
        setReceivedChunks(Array.from({ length: scaledBlock }, (_, idx) => idx + 1));
        setTransferProgress(Math.round((chunk / total) * 100));
        setTransferSpeedMbps(0.0024);

        if (chunk >= total) {
          stopFileTransferSimulation();
          setTransferLogs((prev) => [
            `[COMPLETED] ${cfg.name} reassembled successfully on peer node! Verified SHA-256 Checksum. Total Cost: $0.00`,
            ...prev.slice(0, 15),
          ]);
        }
      }, 150);
    } else {
      setTransferLogs((prev) => [
        `[CONTROL_PLANE] Exchanged file manifest over LoRa (15 km range): "${cfg.name}" • Size: ${cfg.size} • SHA-256: e8f3c9...`,
        `[HANDSHAKE] LoRa negotiated direct P2P Data Channel via ad-hoc 802.11s Wi-Fi / WebRTC / BLE 5.0 ($0.00 Infrastructure)...`,
        `[DATA_STREAM] Streaming 128KB binary chunks with AES-256-CTR encryption at ~${cfg.hybridSpeed}...`,
        ...prev.slice(0, 15),
      ]);

      let chunk = 0;
      const totalChunks = 24;
      transferTimerRef.current = window.setInterval(() => {
        chunk++;
        setReceivedChunks((prev) => [...prev, chunk]);
        setTransferProgress(Math.round((chunk / totalChunks) * 100));
        setTransferSpeedMbps(parseFloat(cfg.hybridSpeed.split(' ')[0]));

        if (chunk >= totalChunks) {
          stopFileTransferSimulation();
          setTransferLogs((prev) => [
            `[COMPLETED] ${cfg.name} (${cfg.size}) transferred in ${cfg.hybridTime} at $0.00 cost!`,
            `[INTEGRITY] AES-256 decrypted, MD5 & SHA-256 validated, file saved to local filesystem.`,
            ...prev.slice(0, 15),
          ]);
        }
      }, 70);
    }
  };

  return (
    <div className="space-y-8">
      {/* Top Banner & Focus Header */}
      <div className="bg-gradient-to-br from-slate-900 via-indigo-950/40 to-slate-900 border border-indigo-500/20 rounded-3xl p-6 sm:p-8 shadow-2xl relative overflow-hidden">
        <div className="absolute -right-12 -top-12 w-80 h-80 bg-indigo-500/10 rounded-full blur-3xl pointer-events-none" />
        <div className="absolute -left-12 -bottom-12 w-80 h-80 bg-purple-500/10 rounded-full blur-3xl pointer-events-none" />

        <div className="relative flex flex-col md:flex-row md:items-center justify-between gap-6">
          <div className="space-y-2 max-w-3xl">
            <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-indigo-500/10 border border-indigo-500/30 text-indigo-400 text-xs font-semibold uppercase tracking-wider">
              <Radio className="w-3.5 h-3.5 animate-pulse" />
              <span>Decentralized Mesh Protocol Study</span>
            </div>
            <h2 className="text-2xl sm:text-3xl font-extrabold text-slate-100 tracking-tight">
              MeshChat Repository & Architecture Study
            </h2>
            <p className="text-slate-300 text-sm sm:text-base leading-relaxed">
              Comprehensive architectural breakdown of <strong className="text-indigo-300">andrewdavidmackenzie/meshchat</strong> — the cross-platform GUI messaging client for <strong className="text-emerald-300">Meshtastic</strong> & <strong className="text-cyan-300">MeshCore</strong> LoRa mesh radios built in <strong className="text-orange-300">Rust</strong> and <strong className="text-purple-300">Slint</strong>.
            </p>
          </div>

          <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-3 shrink-0">
            <a
              href="/MeshChat_Working_Mechanism_and_Technical_Concepts.pdf"
              download="MeshChat – Working Mechanism and Technical Concepts.pdf"
              className="px-4 py-2.5 bg-emerald-600 hover:bg-emerald-500 text-white rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-2 shadow-lg shadow-emerald-600/20"
            >
              <Download className="w-4 h-4" />
              <span>Download Viva PDF</span>
            </a>
            <a
              href="https://github.com/andrewdavidmackenzie/meshchat"
              target="_blank"
              rel="noreferrer"
              className="px-4 py-2.5 bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-200 rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-2 shadow-sm hover:border-slate-600"
            >
              <ExternalLink className="w-4 h-4 text-indigo-400" />
              <span>GitHub Repo</span>
            </a>
            <button
              onClick={fetchMeshChatRepo}
              disabled={loadingRepo}
              className="px-4 py-2.5 bg-indigo-600 hover:bg-indigo-500 text-white rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-2 shadow-lg shadow-indigo-600/20 cursor-pointer"
            >
              <RefreshCw className={`w-4 h-4 ${loadingRepo ? 'animate-spin' : ''}`} />
              <span>Sync Repo Data</span>
            </button>
          </div>
        </div>

        {/* Quick Spec Pills */}
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 mt-6 pt-6 border-t border-slate-800/80 text-xs">
          <div className="bg-slate-950/60 p-3 rounded-xl border border-slate-800 flex items-center gap-3">
            <Cpu className="w-5 h-5 text-orange-400 shrink-0" />
            <div>
              <p className="text-slate-400 text-[10px] uppercase font-semibold">Language / Engine</p>
              <p className="text-slate-100 font-bold">Rust + Slint UI</p>
            </div>
          </div>

          <div className="bg-slate-950/60 p-3 rounded-xl border border-slate-800 flex items-center gap-3">
            <Radio className="w-5 h-5 text-emerald-400 shrink-0" />
            <div>
              <p className="text-slate-400 text-[10px] uppercase font-semibold">Radio Protocols</p>
              <p className="text-slate-100 font-bold">Meshtastic & MeshCore</p>
            </div>
          </div>

          <div className="bg-slate-950/60 p-3 rounded-xl border border-slate-800 flex items-center gap-3">
            <Wifi className="w-5 h-5 text-cyan-400 shrink-0" />
            <div>
              <p className="text-slate-400 text-[10px] uppercase font-semibold">Transport Links</p>
              <p className="text-slate-100 font-bold">BLE & Serial / USB</p>
            </div>
          </div>

          <div className="bg-slate-950/60 p-3 rounded-xl border border-slate-800 flex items-center gap-3">
            <Shield className="w-5 h-5 text-purple-400 shrink-0" />
            <div>
              <p className="text-slate-400 text-[10px] uppercase font-semibold">Mesh Security</p>
              <p className="text-slate-100 font-bold">AES-256-CTR LoRa</p>
            </div>
          </div>
        </div>
      </div>

      {/* Navigation Sub-Tabs */}
      <div className="flex items-center gap-2 overflow-x-auto pb-2 border-b border-slate-800">
        <button
          onClick={() => setActiveSection('architecture')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'architecture'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <Layers className="w-4 h-4" />
          <span>System Architecture & Protocol</span>
        </button>

        <button
          onClick={() => setActiveSection('simulator')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'simulator'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <Compass className="w-4 h-4" />
          <span>Interactive Mesh Simulator</span>
        </button>

        <button
          onClick={() => setActiveSection('file-sharing')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'file-sharing'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <HardDrive className="w-4 h-4 text-emerald-400" />
          <span>Zero-Cost File Sharing & Hybrid Mesh</span>
        </button>

        <button
          onClick={() => setActiveSection('codebase')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'codebase'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <FileCode className="w-4 h-4" />
          <span>Codebase Anatomy</span>
        </button>

        <button
          onClick={() => setActiveSection('live-repo')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'live-repo'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <GitBranch className="w-4 h-4" />
          <span>Live Repo Inspector ({commits.length} Commits)</span>
        </button>

        <button
          onClick={() => setActiveSection('comparison')}
          className={`px-4 py-2 rounded-xl text-xs font-bold transition-all flex items-center gap-2 shrink-0 cursor-pointer ${
            activeSection === 'comparison'
              ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/25'
              : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
          }`}
        >
          <Boxes className="w-4 h-4" />
          <span>Ecosystem Comparison</span>
        </button>
      </div>

      {/* SECTION 1: ARCHITECTURE & PROTOCOL */}
      {activeSection === 'architecture' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {/* Architecture Stack */}
            <div className="lg:col-span-2 space-y-4">
              <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
                <h3 className="text-lg font-bold text-slate-100 mb-2 flex items-center gap-2">
                  <Layers className="w-5 h-5 text-indigo-400" />
                  <span>MeshChat 4-Tier Architectural Stack</span>
                </h3>
                <p className="text-slate-400 text-xs mb-6">
                  MeshChat decouples native GUI rendering from hardware transceiver drivers via an event-driven Rust messaging engine.
                </p>

                <div className="space-y-3">
                  {/* Layer 1 */}
                  <div className="p-4 bg-slate-950/80 border border-purple-500/30 rounded-xl">
                    <div className="flex items-center justify-between gap-2 mb-1.5">
                      <span className="text-xs font-bold uppercase tracking-wider text-purple-400 flex items-center gap-1.5">
                        <span className="w-2 h-2 rounded-full bg-purple-400" />
                        Layer 1: Declarative UI (Slint Markup & Canvas)
                      </span>
                      <span className="text-[10px] font-mono px-2 py-0.5 rounded bg-purple-950 text-purple-300 border border-purple-800">
                        ui/*.slint
                      </span>
                    </div>
                    <p className="text-slate-300 text-xs leading-relaxed">
                      Written in Slint markup language, compiled ahead-of-time into native Rust code via <code className="text-purple-300 font-mono text-[11px]">slint_build</code>. Features WhatsApp/Telegram-inspired channel switching, node discovery drawers, unread badges, and dark mode theming without Chromium/Electron overhead.
                    </p>
                  </div>

                  {/* Layer 2 */}
                  <div className="p-4 bg-slate-950/80 border border-orange-500/30 rounded-xl">
                    <div className="flex items-center justify-between gap-2 mb-1.5">
                      <span className="text-xs font-bold uppercase tracking-wider text-orange-400 flex items-center gap-1.5">
                        <span className="w-2 h-2 rounded-full bg-orange-400" />
                        Layer 2: Core State Engine & Dispatcher (Rust)
                      </span>
                      <span className="text-[10px] font-mono px-2 py-0.5 rounded bg-orange-950 text-orange-300 border border-orange-800">
                        src/main.rs & src/state.rs
                      </span>
                    </div>
                    <p className="text-slate-300 text-xs leading-relaxed">
                      Async event reactor using Tokio/Crossbeam. Handles state caching for known nodes, channel keys, message queue persistence, auto-reconnection state machines, and bidirectional callback synchronization with Slint structs.
                    </p>
                  </div>

                  {/* Layer 3 */}
                  <div className="p-4 bg-slate-950/80 border border-cyan-500/30 rounded-xl">
                    <div className="flex items-center justify-between gap-2 mb-1.5">
                      <span className="text-xs font-bold uppercase tracking-wider text-cyan-400 flex items-center gap-1.5">
                        <span className="w-2 h-2 rounded-full bg-cyan-400" />
                        Layer 3: Radio Adapter Crates
                      </span>
                      <span className="text-[10px] font-mono px-2 py-0.5 rounded bg-cyan-950 text-cyan-300 border border-cyan-800">
                        meshtastic-rs & meshcore-rs
                      </span>
                    </div>
                    <p className="text-slate-300 text-xs leading-relaxed">
                      Modular protocol adapters that interface directly with Meshtastic protobuf schemas and MeshCore binary packets. Decouples the application logic from specific hardware variants.
                    </p>
                  </div>

                  {/* Layer 4 */}
                  <div className="p-4 bg-slate-950/80 border border-emerald-500/30 rounded-xl">
                    <div className="flex items-center justify-between gap-2 mb-1.5">
                      <span className="text-xs font-bold uppercase tracking-wider text-emerald-400 flex items-center gap-1.5">
                        <span className="w-2 h-2 rounded-full bg-emerald-400" />
                        Layer 4: Physical Radio Hardware (LoRa / BLE / Serial)
                      </span>
                      <span className="text-[10px] font-mono px-2 py-0.5 rounded bg-emerald-950 text-emerald-300 border border-emerald-800">
                        ESP32 / NRF52840 / SX1262
                      </span>
                    </div>
                    <p className="text-slate-300 text-xs leading-relaxed">
                      Physical LoRa transceiver modules (LilyGO T-Beam, Heltec V3, RAK Wireless) connected over Bluetooth Low Energy GATT characteristics or USB serial UART baud at 115200 bps.
                    </p>
                  </div>
                </div>
              </div>

              {/* LoRa Packet Framing Specification */}
              <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
                <h4 className="text-base font-bold text-slate-100 mb-3 flex items-center gap-2">
                  <Shield className="w-4 h-4 text-indigo-400" />
                  <span>LoRa Mesh Packet Header & Payload Framing</span>
                </h4>
                <p className="text-slate-400 text-xs mb-4">
                  Mesh packets are constrained by LoRa MTU limits (maximum 237 bytes). Every packet contains hop routing headers, deduplication hashes, and AES encrypted payloads.
                </p>

                <div className="grid grid-cols-2 sm:grid-cols-6 gap-2 text-center text-xs font-mono">
                  <div className="bg-slate-950 p-2.5 rounded-lg border border-indigo-500/40">
                    <span className="text-[10px] text-slate-400 block font-sans">Destination</span>
                    <span className="text-indigo-300 font-bold">4 Bytes</span>
                    <span className="text-[9px] text-slate-500 block">Node / Broadcast</span>
                  </div>
                  <div className="bg-slate-950 p-2.5 rounded-lg border border-indigo-500/40">
                    <span className="text-[10px] text-slate-400 block font-sans">Sender ID</span>
                    <span className="text-indigo-300 font-bold">4 Bytes</span>
                    <span className="text-[9px] text-slate-500 block">Source Hash</span>
                  </div>
                  <div className="bg-slate-950 p-2.5 rounded-lg border border-indigo-500/40">
                    <span className="text-[10px] text-slate-400 block font-sans">Packet ID</span>
                    <span className="text-indigo-300 font-bold">4 Bytes</span>
                    <span className="text-[9px] text-slate-500 block">Deduplication</span>
                  </div>
                  <div className="bg-slate-950 p-2.5 rounded-lg border border-indigo-500/40">
                    <span className="text-[10px] text-slate-400 block font-sans">Flags & Hop</span>
                    <span className="text-indigo-300 font-bold">1 Byte</span>
                    <span className="text-[9px] text-slate-500 block">TTL (0-7) + WantAck</span>
                  </div>
                  <div className="bg-slate-950 p-2.5 rounded-lg border border-indigo-500/40">
                    <span className="text-[10px] text-slate-400 block font-sans">Channel Hash</span>
                    <span className="text-indigo-300 font-bold">1 Byte</span>
                    <span className="text-[9px] text-slate-500 block">PSK Key Slot</span>
                  </div>
                  <div className="bg-indigo-950/60 p-2.5 rounded-lg border border-indigo-500">
                    <span className="text-[10px] text-indigo-300 block font-sans">Payload</span>
                    <span className="text-white font-bold">&le; 223 Bytes</span>
                    <span className="text-[9px] text-indigo-400 block">AES-256-CTR</span>
                  </div>
                </div>
              </div>
            </div>

            {/* Sidebar Deep Dive */}
            <div className="space-y-4">
              <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
                <h4 className="text-sm font-bold text-slate-100 uppercase tracking-wider mb-4 flex items-center gap-2 text-indigo-400">
                  <Zap className="w-4 h-4" />
                  <span>Key Protocol Insights</span>
                </h4>

                <div className="space-y-4 text-xs">
                  <div>
                    <h5 className="font-bold text-slate-200 mb-1">Managed Flooding Algorithm</h5>
                    <p className="text-slate-400 leading-relaxed">
                      Nodes re-transmit broadcast packets if their internal deduplication cache does not have the packet ID, and if HopLimit &gt; 0. Randomized back-off timing prevents RF packet collisions.
                    </p>
                  </div>

                  <div className="pt-3 border-t border-slate-800">
                    <h5 className="font-bold text-slate-200 mb-1">Store-and-Forward</h5>
                    <p className="text-slate-400 leading-relaxed">
                      Designated router nodes can store direct messages for sleeping or out-of-range nodes, delivering them once the destination node announces presence.
                    </p>
                  </div>

                  <div className="pt-3 border-t border-slate-800">
                    <h5 className="font-bold text-slate-200 mb-1">Auto-Acknowledgment (ACK)</h5>
                    <p className="text-slate-400 leading-relaxed">
                      MeshChat displays real-time ACK indicators. When sending a direct message with <code className="text-indigo-300">want_ack = true</code>, the recipient radio broadcasts an explicit routing ACK.
                    </p>
                  </div>

                  <div className="pt-3 border-t border-slate-800">
                    <h5 className="font-bold text-slate-200 mb-1">Zero Cloud Dependency</h5>
                    <p className="text-slate-400 leading-relaxed">
                      Operates 100% off-grid across ISM radio frequencies (433MHz, 868MHz, 915MHz) without internet, cellular towers, or central servers.
                    </p>
                  </div>
                </div>
              </div>

              <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
                <h4 className="text-sm font-bold text-slate-100 uppercase tracking-wider mb-3 text-emerald-400 flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4" />
                  <span>Target Platforms</span>
                </h4>
                <ul className="space-y-2 text-xs text-slate-300">
                  <li className="flex items-center gap-2">
                    <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                    <span>macOS (Apple Silicon & Intel x86_64)</span>
                  </li>
                  <li className="flex items-center gap-2">
                    <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                    <span>Linux (Ubuntu, Debian, Raspberry Pi ARM64)</span>
                  </li>
                  <li className="flex items-center gap-2">
                    <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                    <span>Windows (x86_64 Native GUI)</span>
                  </li>
                </ul>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* SECTION 2: INTERACTIVE SIMULATOR */}
      {activeSection === 'simulator' && (
        <div className="space-y-6">
          <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
              <div>
                <h3 className="text-lg font-bold text-slate-100 flex items-center gap-2">
                  <Compass className="w-5 h-5 text-indigo-400" />
                  <span>Interactive Mesh Network Topology Simulator</span>
                </h3>
                <p className="text-slate-400 text-xs">
                  Simulate LoRa packet propagation, multi-hop routing, SNR degradation, and node failure scenarios.
                </p>
              </div>

              <div className="flex items-center gap-2">
                <button
                  onClick={() => {
                    setNodes((prev) => prev.map((n) => ({ ...n, online: true })));
                    setSimLogs(['[RESET] Topology reset to all nodes online.']);
                    setActivePacket(null);
                  }}
                  className="px-3 py-1.5 bg-slate-800 hover:bg-slate-700 text-slate-300 rounded-xl text-xs font-semibold flex items-center gap-1.5 transition-colors cursor-pointer"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                  <span>Reset Nodes</span>
                </button>
              </div>
            </div>

            {/* Visual Canvas Area */}
            <div className="relative w-full h-80 bg-slate-950 rounded-2xl border border-slate-800/80 overflow-hidden p-4 mb-6">
              {/* Radio Wave Grid lines */}
              <div className="absolute inset-0 bg-[radial-gradient(#1e293b_1px,transparent_1px)] [background-size:24px_24px] opacity-40" />

              {/* Connecting lines between neighboring nodes */}
              <svg className="absolute inset-0 w-full h-full pointer-events-none">
                {/* Node A to B and C */}
                <line x1="15%" y1="50%" x2="38%" y2="25%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />
                <line x1="15%" y1="50%" x2="42%" y2="75%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />
                {/* B to D and E */}
                <line x1="38%" y1="25%" x2="68%" y2="35%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />
                {/* C to E and D */}
                <line x1="42%" y1="75%" x2="68%" y2="35%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />
                <line x1="42%" y1="75%" x2="88%" y2="55%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />
                <line x1="68%" y1="35%" x2="88%" y2="55%" stroke="#334155" strokeWidth="2" strokeDasharray="4" />

                {/* Animated active packet path */}
                {activePacket && activePacket.status !== 'dropped' && (() => {
                  const hop1Node =
                    activePacket.visitedNodes.includes('Node-B')
                      ? nodes.find((n) => n.id === 'Node-B')
                      : nodes.find((n) => n.id === 'Node-C');
                  const cx =
                    activePacket.currentHop === 0
                      ? '15%'
                      : activePacket.currentHop === 1 && hop1Node
                      ? `${hop1Node.x}%`
                      : '88%';
                  const cy =
                    activePacket.currentHop === 0
                      ? '50%'
                      : activePacket.currentHop === 1 && hop1Node
                      ? `${hop1Node.y}%`
                      : '55%';
                  return <circle cx={cx} cy={cy} r="8" fill="#10b981" className="animate-ping" />;
                })()}
              </svg>

              {/* Node components positioned in topology */}
              {nodes.map((node) => {
                const isVisited = activePacket?.visitedNodes.includes(node.id);
                return (
                  <div
                    key={node.id}
                    style={{ left: `${node.x}%`, top: `${node.y}%` }}
                    className="absolute -translate-x-1/2 -translate-y-1/2 group cursor-pointer"
                    onClick={() => toggleNodeStatus(node.id)}
                  >
                    <div
                      className={`relative p-3 rounded-2xl border transition-all duration-300 flex flex-col items-center gap-1 shadow-lg ${
                        !node.online
                          ? 'bg-slate-900/60 border-red-500/40 opacity-60'
                          : isVisited
                          ? 'bg-indigo-950 border-indigo-400 ring-2 ring-indigo-500/50 shadow-indigo-500/30'
                          : node.role === 'sender'
                          ? 'bg-indigo-900/80 border-indigo-500'
                          : 'bg-slate-900 border-slate-700 hover:border-slate-500'
                      }`}
                    >
                      <Radio
                        className={`w-5 h-5 ${
                          !node.online
                            ? 'text-red-400'
                            : isVisited
                            ? 'text-indigo-300 animate-bounce'
                            : node.role === 'sender'
                            ? 'text-indigo-400'
                            : 'text-slate-300'
                        }`}
                      />
                      <span className="text-[11px] font-bold text-slate-100 whitespace-nowrap">
                        {node.name}
                      </span>
                      <span
                        className={`text-[9px] font-semibold px-1.5 py-0.2 rounded-full uppercase ${
                          !node.online
                            ? 'bg-red-950 text-red-400'
                            : node.role === 'sender'
                            ? 'bg-indigo-950 text-indigo-300'
                            : node.role === 'receiver'
                            ? 'bg-emerald-950 text-emerald-300'
                            : 'bg-slate-800 text-slate-400'
                        }`}
                      >
                        {node.online ? node.role : 'OFFLINE'}
                      </span>

                      {/* Tooltip on hover */}
                      <div className="absolute bottom-full mb-2 hidden group-hover:flex flex-col bg-slate-950 border border-slate-700 text-slate-200 p-2 rounded-lg text-[10px] whitespace-nowrap z-20 shadow-2xl pointer-events-none">
                        <span>SNR: {node.snr} dB</span>
                        <span>Battery: {node.battery}%</span>
                        <span className="text-indigo-400 font-medium">Click to toggle Online/Offline</span>
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>

            {/* Simulation Controls */}
            <div className="grid grid-cols-1 md:grid-cols-3 gap-4 p-4 bg-slate-950 rounded-2xl border border-slate-800">
              <div className="space-y-2">
                <label className="block text-xs font-semibold text-slate-300">Message Text Payload</label>
                <input
                  type="text"
                  value={simMessage}
                  onChange={(e) => setSimMessage(e.target.value)}
                  className="w-full px-3 py-2 bg-slate-900 border border-slate-800 rounded-xl text-xs text-slate-100 focus:outline-none focus:border-indigo-500"
                />
              </div>

              <div className="space-y-2">
                <label className="block text-xs font-semibold text-slate-300">Transmission Mode</label>
                <div className="flex gap-2">
                  <button
                    onClick={() => setSimTarget('broadcast')}
                    className={`flex-1 py-2 rounded-xl text-xs font-semibold transition-colors cursor-pointer ${
                      simTarget === 'broadcast'
                        ? 'bg-indigo-600 text-white'
                        : 'bg-slate-900 text-slate-400 hover:text-slate-200 border border-slate-800'
                    }`}
                  >
                    Broadcast (^all)
                  </button>
                  <button
                    onClick={() => setSimTarget('Node-E')}
                    className={`flex-1 py-2 rounded-xl text-xs font-semibold transition-colors cursor-pointer ${
                      simTarget === 'Node-E'
                        ? 'bg-indigo-600 text-white'
                        : 'bg-slate-900 text-slate-400 hover:text-slate-200 border border-slate-800'
                    }`}
                  >
                    Direct (Echo Base)
                  </button>
                </div>
              </div>

              <div className="space-y-2 flex flex-col justify-end">
                <div className="flex items-center justify-between text-xs text-slate-400">
                  <span>Hop Limit (TTL): {hopLimit}</span>
                </div>
                <div className="flex items-center gap-2">
                  <input
                    type="range"
                    min="1"
                    max="7"
                    value={hopLimit}
                    onChange={(e) => setHopLimit(Number(e.target.value))}
                    className="flex-1 accent-indigo-500 cursor-pointer"
                  />
                  <button
                    onClick={runPacketSimulation}
                    className="px-4 py-2 bg-indigo-600 hover:bg-indigo-500 text-white font-bold text-xs rounded-xl flex items-center gap-1.5 shrink-0 transition-all shadow-md shadow-indigo-600/20 cursor-pointer"
                  >
                    <Send className="w-3.5 h-3.5" />
                    <span>Send Packet</span>
                  </button>
                </div>
              </div>
            </div>

            {/* Live Terminal Logs */}
            <div className="mt-6 p-4 bg-slate-950 rounded-2xl border border-slate-800">
              <div className="flex items-center justify-between mb-2">
                <span className="text-xs font-mono text-slate-400 flex items-center gap-2">
                  <Terminal className="w-3.5 h-3.5 text-indigo-400" />
                  <span>LoRa MAC & Mesh Protocol Event Stream</span>
                </span>
                <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
              </div>
              <div className="font-mono text-[11px] text-slate-300 space-y-1 max-h-40 overflow-y-auto pr-2">
                {simLogs.map((log, idx) => {
                  const endBracket = log.indexOf(']');
                  const prefix = endBracket >= 0 ? log.slice(0, endBracket + 1) : '';
                  const rest = endBracket >= 0 ? log.slice(endBracket + 1) : log;
                  return (
                    <div key={idx} className="leading-relaxed">
                      {prefix && <span className="text-indigo-400">{prefix}</span>}
                      <span>{rest}</span>
                    </div>
                  );
                })}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* SECTION: ZERO-COST HYBRID FILE SHARING */}
      {activeSection === 'file-sharing' && (
        <div className="space-y-6">
          {/* Main Interactive Card */}
          <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
            <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 mb-6">
              <div>
                <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-emerald-500/10 border border-emerald-500/30 text-emerald-400 text-[11px] font-bold uppercase tracking-wider mb-2">
                  <HardDrive className="w-3.5 h-3.5" />
                  <span>100% Free & Off-Grid (Zero Infrastructure Cost)</span>
                </div>
                <h3 className="text-xl font-bold text-slate-100 flex items-center gap-2">
                  <span>Hybrid Dual-Band Mesh: Zero-Cost File Transfer Engine</span>
                </h3>
                <p className="text-slate-400 text-xs mt-1">
                  Combines <strong className="text-indigo-300">Long-Range Sub-GHz LoRa (Control Plane)</strong> with <strong className="text-emerald-300">High-Speed Ad-Hoc P2P Wi-Fi / BLE 5.0 (Data Plane)</strong> to send large files at <span className="text-emerald-400 font-bold">$0.00 forever</span> without internet, servers, or cellular SIMs.
                </p>
              </div>

              {/* Zero-Cost Meter */}
              <div className="bg-slate-950 p-3.5 rounded-2xl border border-emerald-500/20 flex items-center gap-4 shrink-0">
                <div className="text-right">
                  <p className="text-[10px] uppercase font-bold text-slate-400">Total Infrastructure Bill</p>
                  <p className="text-2xl font-black text-emerald-400 font-mono">$0.00 / mo</p>
                </div>
                <div className="w-10 h-10 rounded-xl bg-emerald-500/10 border border-emerald-500/30 flex items-center justify-center text-emerald-400">
                  <Zap className="w-5 h-5" />
                </div>
              </div>
            </div>

            {/* Interactive File Selector */}
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 mb-6">
              {(Object.keys(fileConfigs) as Array<keyof typeof fileConfigs>).map((key) => {
                const item = fileConfigs[key];
                const isSelected = selectedFileType === key;
                return (
                  <button
                    key={key}
                    onClick={() => {
                      stopFileTransferSimulation();
                      setSelectedFileType(key);
                      setTransferProgress(0);
                      setReceivedChunks([]);
                    }}
                    className={`p-3.5 rounded-xl border text-left transition-all cursor-pointer ${
                      isSelected
                        ? 'bg-indigo-950/40 border-indigo-500 text-slate-100 shadow-md shadow-indigo-500/10'
                        : 'bg-slate-950 border-slate-800 text-slate-400 hover:border-slate-700 hover:text-slate-200'
                    }`}
                  >
                    <div className="flex items-center justify-between mb-1.5">
                      <span className="font-mono text-xs font-bold text-indigo-400 uppercase">.{key}</span>
                      <span className="text-[10px] px-2 py-0.5 rounded-full bg-slate-900 border border-slate-800 text-slate-300 font-semibold font-mono">
                        {item.size}
                      </span>
                    </div>
                    <p className="font-bold text-xs text-slate-200 truncate">{item.name}</p>
                    <p className="text-[11px] text-slate-400 mt-1 line-clamp-1">{item.label}</p>
                  </button>
                );
              })}
            </div>

            {/* Transfer Mode Configuration & Trigger */}
            <div className="p-4 bg-slate-950 rounded-2xl border border-slate-800 mb-6">
              <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
                {/* Mode Selector */}
                <div className="flex flex-wrap items-center gap-3">
                  <span className="text-xs font-bold text-slate-300">Radio Transfer Strategy:</span>
                  <div className="inline-flex p-1 bg-slate-900 border border-slate-800 rounded-xl">
                    <button
                      onClick={() => setFileTransferMode('hybrid')}
                      className={`px-3 py-1.5 rounded-lg text-xs font-bold transition-all cursor-pointer ${
                        fileTransferMode === 'hybrid'
                          ? 'bg-emerald-600 text-white shadow-sm'
                          : 'text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      ⚡ Hybrid Dual-Band (LoRa + P2P Data)
                    </button>
                    <button
                      onClick={() => setFileTransferMode('pure-lora')}
                      className={`px-3 py-1.5 rounded-lg text-xs font-bold transition-all cursor-pointer ${
                        fileTransferMode === 'pure-lora'
                          ? 'bg-indigo-600 text-white shadow-sm'
                          : 'text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      📻 Pure Sub-GHz LoRa Only
                    </button>
                  </div>
                </div>

                {/* Start Action Button */}
                <button
                  disabled={isTransferring}
                  onClick={startFileTransferSimulation}
                  className={`px-5 py-2.5 rounded-xl font-bold text-xs flex items-center justify-center gap-2 transition-all cursor-pointer ${
                    isTransferring
                      ? 'bg-slate-800 text-slate-500 cursor-not-allowed'
                      : 'bg-emerald-600 hover:bg-emerald-500 text-white shadow-lg shadow-emerald-600/25 active:scale-95'
                  }`}
                >
                  <Play className="w-4 h-4 fill-current" />
                  <span>{isTransferring ? 'Streaming Chunks...' : 'Transmit Zero-Cost File'}</span>
                </button>
              </div>
            </div>

            {/* Live Visual Transfer Canvas & Chunk Matrix */}
            <div className="bg-slate-950 p-5 rounded-2xl border border-slate-800 mb-6">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-4">
                <div>
                  <h4 className="text-sm font-bold text-slate-200 flex items-center gap-2">
                    <Activity className="w-4 h-4 text-emerald-400" />
                    <span>Real-Time Binary Chunk Streaming & Reassembly Matrix</span>
                  </h4>
                  <p className="text-[11px] text-slate-400">
                    File: <span className="font-mono text-indigo-300">{fileConfigs[selectedFileType].name}</span> ({fileConfigs[selectedFileType].size})
                  </p>
                </div>

                <div className="flex items-center gap-3 text-xs font-mono">
                  <span className="text-slate-400">Throughput: <strong className="text-emerald-400">{transferSpeedMbps > 0 ? `${transferSpeedMbps} Mbps` : '0 Mbps'}</strong></span>
                  <span className="text-slate-400">Progress: <strong className="text-indigo-300">{transferProgress}%</strong></span>
                </div>
              </div>

              {/* Progress Bar */}
              <div className="w-full bg-slate-900 rounded-full h-3.5 mb-4 overflow-hidden border border-slate-800 p-0.5">
                <div
                  className="bg-gradient-to-r from-indigo-500 via-cyan-400 to-emerald-400 h-full rounded-full transition-all duration-150"
                  style={{ width: `${transferProgress}%` }}
                />
              </div>

              {/* Visual Binary Chunk Grid (24 Blocks) */}
              <div className="space-y-2">
                <div className="flex items-center justify-between text-[10px] text-slate-400 uppercase font-semibold">
                  <span>Packet Chunk Buffer (AES-256 Encrypted Slices)</span>
                  <span>{receivedChunks.length} / {fileTransferMode === 'pure-lora' ? fileConfigs[selectedFileType].pureLoraChunks : 24} Chunks Reassembled</span>
                </div>

                <div className="grid grid-cols-6 sm:grid-cols-12 gap-1.5">
                  {Array.from({ length: 24 }).map((_, idx) => {
                    const isDone = receivedChunks.includes(idx + 1);
                    return (
                      <div
                        key={idx}
                        className={`h-7 rounded-md border flex items-center justify-center text-[9px] font-mono font-bold transition-all ${
                          isDone
                            ? 'bg-emerald-500/20 border-emerald-500/60 text-emerald-300 shadow-sm shadow-emerald-500/20'
                            : 'bg-slate-900 border-slate-800 text-slate-600'
                        }`}
                      >
                        #{idx}
                      </div>
                    );
                  })}
                </div>
              </div>
            </div>

            {/* Live Terminal Protocol Logs */}
            <div className="p-4 bg-slate-950 rounded-2xl border border-slate-800">
              <div className="flex items-center justify-between mb-2">
                <span className="text-xs font-mono text-slate-400 flex items-center gap-2">
                  <Terminal className="w-3.5 h-3.5 text-emerald-400" />
                  <span>Dual-Band Protocol & Zero-Cost Pipeline Stream</span>
                </span>
                <span className="text-[10px] text-emerald-400 font-mono font-bold">COST: $0.00</span>
              </div>
              <div className="font-mono text-[11px] text-slate-300 space-y-1 max-h-36 overflow-y-auto pr-2">
                {transferLogs.map((log, idx) => {
                  const endBracket = log.indexOf(']');
                  const prefix = endBracket >= 0 ? log.slice(0, endBracket + 1) : '';
                  const rest = endBracket >= 0 ? log.slice(endBracket + 1) : log;
                  return (
                    <div key={idx} className="leading-relaxed">
                      {prefix && <span className="text-emerald-400">{prefix}</span>}
                      <span>{rest}</span>
                    </div>
                  );
                })}
              </div>
            </div>
          </div>

          {/* Educational Architecture Deep-Dive: Why it Costs $0.00 & How it Works */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="bg-slate-900 border border-slate-800 rounded-2xl p-5 space-y-3">
              <div className="w-9 h-9 rounded-xl bg-indigo-500/10 border border-indigo-500/20 flex items-center justify-center text-indigo-400">
                <Radio className="w-5 h-5" />
              </div>
              <h4 className="font-bold text-slate-100 text-sm">1. Control Plane (LoRa 915 MHz)</h4>
              <p className="text-slate-400 text-xs leading-relaxed">
                Uses license-free Sub-GHz radio waves to broadcast lightweight file availability manifests (file name, SHA-256 hash, size, and encryption signature) across <strong>10 km to 30 km</strong>.
              </p>
            </div>

            <div className="bg-slate-900 border border-slate-800 rounded-2xl p-5 space-y-3">
              <div className="w-9 h-9 rounded-xl bg-emerald-500/10 border border-emerald-500/20 flex items-center justify-center text-emerald-400">
                <Wifi className="w-5 h-5" />
              </div>
              <h4 className="font-bold text-slate-100 text-sm">2. Data Plane (P2P Wi-Fi / BLE 5.0)</h4>
              <p className="text-slate-400 text-xs leading-relaxed">
                Once peers negotiate via LoRa, they open an ad-hoc direct link (802.11s Wi-Fi mesh, ESP-NOW, or WebRTC data channel) to blast multi-megabyte binary payloads at <strong>10 to 54+ Mbps</strong>.
              </p>
            </div>

            <div className="bg-slate-900 border border-slate-800 rounded-2xl p-5 space-y-3">
              <div className="w-9 h-9 rounded-xl bg-amber-500/10 border border-amber-500/20 flex items-center justify-center text-amber-400">
                <Shield className="w-5 h-5" />
              </div>
              <h4 className="font-bold text-slate-100 text-sm">3. Zero-Cost Guarantee ($0.00)</h4>
              <p className="text-slate-400 text-xs leading-relaxed">
                Operates on free ISM radio spectrum and direct device-to-device hardware links. <strong>No cloud servers (AWS/Azure), no cellular SIM plans, no ISP bandwidth billing, and no database charges.</strong>
              </p>
            </div>
          </div>
        </div>
      )}

      {/* SECTION 3: CODEBASE ANATOMY */}
      {activeSection === 'codebase' && (
        <div className="space-y-6">
          <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
            <h3 className="text-lg font-bold text-slate-100 mb-2 flex items-center gap-2">
              <FileCode className="w-5 h-5 text-indigo-400" />
              <span>MeshChat Repository Source Code Breakdown</span>
            </h3>
            <p className="text-slate-400 text-xs mb-6">
              Core module organization of <code className="text-indigo-300">andrewdavidmackenzie/meshchat</code>:
            </p>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4 text-xs font-mono">
              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-indigo-400 font-bold font-sans text-sm">
                  <Code2 className="w-4 h-4" />
                  <span>src/main.rs</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  Application entry point. Initializes the Slint window instance, creates async channels between the radio backend thread and the UI event loop, and restores saved device preferences.
                </p>
                <div className="bg-slate-900 p-2.5 rounded border border-slate-800/80 text-[11px] text-slate-300">
                  <code>slint::spawn_local(async move {'{'} ... {'}'})</code>
                </div>
              </div>

              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-purple-400 font-bold font-sans text-sm">
                  <Layers className="w-4 h-4" />
                  <span>ui/appwindow.slint</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  Declarative layout specifications for the chat screen, sidebar node lists, message input bars, channel badges, and connection status modals.
                </p>
                <div className="bg-slate-900 p-2.5 rounded border border-slate-800/80 text-[11px] text-slate-300">
                  <code>export component AppWindow inherits Window {'{'} ... {'}'}</code>
                </div>
              </div>

              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-cyan-400 font-bold font-sans text-sm">
                  <Radio className="w-4 h-4" />
                  <span>src/meshtastic.rs</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  Wrapper around the <code className="text-cyan-300">meshtastic-rs</code> crate. Manages BLE device scanning, GATT UUID subscriptions, Protobuf decoding, and channel encryption keys.
                </p>
              </div>

              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-emerald-400 font-bold font-sans text-sm">
                  <Activity className="w-4 h-4" />
                  <span>src/meshcore.rs</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  Adapter for MeshCore protocol radio firmwares. Enables cross-protocol interoperability so users can connect to both standard Meshtastic nodes and MeshCore devices.
                </p>
              </div>

              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-amber-400 font-bold font-sans text-sm">
                  <HardDrive className="w-4 h-4" />
                  <span>build.rs</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  Cargo build script that triggers the Slint compiler to generate Rust type bindings from <code className="text-amber-300">.slint</code> source files before main compilation.
                </p>
              </div>

              <div className="p-4 bg-slate-950 rounded-xl border border-slate-800 space-y-2">
                <div className="flex items-center gap-2 text-blue-400 font-bold font-sans text-sm">
                  <Shield className="w-4 h-4" />
                  <span>.github/workflows/build.yml</span>
                </div>
                <p className="text-slate-400 font-sans leading-relaxed">
                  CI/CD pipeline compiling native release binaries for macOS (DMG/App bundle), Ubuntu (.deb/AppImage), and Windows executables.
                </p>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* SECTION 4: LIVE REPO INSPECTOR */}
      {activeSection === 'live-repo' && (
        <div className="space-y-6">
          <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
              <div>
                <h3 className="text-lg font-bold text-slate-100 flex items-center gap-2">
                  <GitBranch className="w-5 h-5 text-indigo-400" />
                  <span>Live GitHub Synchronization</span>
                </h3>
                <p className="text-slate-400 text-xs">
                  Real-time statistics, commit log, and issues from <a href="https://github.com/andrewdavidmackenzie/meshchat" target="_blank" rel="noreferrer" className="text-indigo-400 underline">andrewdavidmackenzie/meshchat</a>
                </p>
              </div>

              {repoData && (
                <div className="flex items-center gap-3 text-xs">
                  <span className="px-3 py-1 bg-slate-950 border border-slate-800 rounded-xl text-slate-300">
                    ⭐ {repoData.stargazers_count} Stars
                  </span>
                  <span className="px-3 py-1 bg-slate-950 border border-slate-800 rounded-xl text-slate-300">
                    🍴 {repoData.forks_count} Forks
                  </span>
                  <span className="px-3 py-1 bg-slate-950 border border-slate-800 rounded-xl text-slate-300">
                    ⚠️ {repoData.open_issues_count} Issues
                  </span>
                </div>
              )}
            </div>

            {repoError && (
              <div className="mb-4 p-3.5 bg-red-950/40 border border-red-500/30 rounded-xl text-red-200 text-xs flex items-center gap-2">
                <AlertTriangle className="w-4 h-4 text-red-400 shrink-0" />
                <span>{repoError}</span>
              </div>
            )}

            {loadingRepo ? (
              <div className="py-12 flex flex-col items-center justify-center gap-3">
                <RefreshCw className="w-6 h-6 text-indigo-400 animate-spin" />
                <p className="text-slate-400 text-xs">Fetching repository data from GitHub...</p>
              </div>
            ) : (
              <div className="space-y-6">
                {/* Recent Commits List */}
                <div>
                  <h4 className="text-sm font-bold text-slate-200 mb-3 flex items-center gap-2">
                    <Activity className="w-4 h-4 text-indigo-400" />
                    <span>Recent Commit History</span>
                  </h4>

                  <div className="space-y-2.5 max-h-72 overflow-y-auto pr-1">
                    {commits.map((c) => (
                      <div
                        key={c.sha}
                        className="p-3 bg-slate-950 border border-slate-800 rounded-xl flex items-center justify-between gap-3 text-xs"
                      >
                        <div className="min-w-0">
                          <p className="font-semibold text-slate-200 truncate">{c.commit.message}</p>
                          <p className="text-[11px] text-slate-500 mt-0.5">
                            By {c.commit.author.name} • {new Date(c.commit.author.date).toLocaleDateString()}
                          </p>
                        </div>
                        <a
                          href={c.html_url}
                          target="_blank"
                          rel="noreferrer"
                          className="px-2 py-1 bg-slate-900 hover:bg-slate-800 border border-slate-800 text-indigo-300 font-mono text-[11px] rounded transition-colors shrink-0"
                        >
                          {c.sha.substring(0, 7)}
                        </a>
                      </div>
                    ))}
                  </div>
                </div>

                {/* Open Issues */}
                {issues.length > 0 && (
                  <div className="pt-6 border-t border-slate-800">
                    <h4 className="text-sm font-bold text-slate-200 mb-3 flex items-center gap-2">
                      <AlertTriangle className="w-4 h-4 text-amber-400" />
                      <span>Tracked Issues & Roadmap Items</span>
                    </h4>

                    <div className="space-y-2 max-h-60 overflow-y-auto pr-1">
                      {issues.map((issue) => (
                        <div
                          key={issue.id}
                          className="p-3 bg-slate-950 border border-slate-800 rounded-xl flex items-center justify-between gap-3 text-xs"
                        >
                          <div className="flex items-center gap-2 min-w-0">
                            <span className="text-amber-400 font-mono font-bold">#{issue.number}</span>
                            <span className="text-slate-300 truncate">{issue.title}</span>
                          </div>
                          <a
                            href={issue.html_url}
                            target="_blank"
                            rel="noreferrer"
                            className="text-indigo-400 hover:underline shrink-0"
                          >
                            View on GitHub
                          </a>
                        </div>
                      ))}
                    </div>
                  </div>
                )}

                {/* README Preview */}
                {readme && (
                  <div className="pt-6 border-t border-slate-800">
                    <h4 className="text-sm font-bold text-slate-200 mb-3 flex items-center gap-2">
                      <BookOpen className="w-4 h-4 text-emerald-400" />
                      <span>Repository README.md</span>
                    </h4>
                    <pre className="p-4 bg-slate-950 border border-slate-800 rounded-xl text-xs font-mono text-slate-300 overflow-auto max-h-64 whitespace-pre-wrap leading-relaxed">
                      {readme}
                    </pre>
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* SECTION 5: COMPARISON MATRIX */}
      {activeSection === 'comparison' && (
        <div className="space-y-6">
          <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
            <h3 className="text-lg font-bold text-slate-100 mb-2 flex items-center gap-2">
              <Boxes className="w-5 h-5 text-indigo-400" />
              <span>Mesh Chat Client & Protocol Comparative Matrix</span>
            </h3>
            <p className="text-slate-400 text-xs mb-6">
              How MeshChat (Rust + Slint) compares against alternative decentralized mesh messaging implementations:
            </p>

            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs border-collapse">
                <thead>
                  <tr className="border-b border-slate-800 bg-slate-950 text-slate-400 uppercase tracking-wider text-[10px]">
                    <th className="p-3.5 rounded-tl-xl font-bold">Client / Project</th>
                    <th className="p-3.5 font-bold">Tech Stack</th>
                    <th className="p-3.5 font-bold">Transport Medium</th>
                    <th className="p-3.5 font-bold">Memory / Resource Footprint</th>
                    <th className="p-3.5 font-bold">Radio Firmwares</th>
                    <th className="p-3.5 rounded-tr-xl font-bold">Off-Grid Capability</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/80 text-slate-300">
                  <tr className="bg-indigo-950/20">
                    <td className="p-3.5 font-bold text-indigo-300">MeshChat (andrewdavidmackenzie)</td>
                    <td className="p-3.5">Rust + Slint GUI</td>
                    <td className="p-3.5">BLE + USB Serial</td>
                    <td className="p-3.5 text-emerald-400 font-semibold">&lt; 35 MB RAM (Ultra-light)</td>
                    <td className="p-3.5">Meshtastic + MeshCore</td>
                    <td className="p-3.5 text-emerald-400 font-bold">100% (No Internet)</td>
                  </tr>
                  <tr>
                    <td className="p-3.5 font-bold text-slate-200">Meshtastic Web (Official)</td>
                    <td className="p-3.5">TypeScript + Vue / React</td>
                    <td className="p-3.5">Web Bluetooth / Web Serial</td>
                    <td className="p-3.5 text-amber-400">120 - 250 MB RAM (Browser)</td>
                    <td className="p-3.5">Meshtastic only</td>
                    <td className="p-3.5 text-emerald-400 font-bold">100% (Local host)</td>
                  </tr>
                  <tr>
                    <td className="p-3.5 font-bold text-slate-200">Briar Project</td>
                    <td className="p-3.5">Java / Kotlin + Tor / BTP</td>
                    <td className="p-3.5">Bluetooth / Wi-Fi / Tor</td>
                    <td className="p-3.5 text-slate-400">Moderate (~80 MB)</td>
                    <td className="p-3.5">Custom P2P Protocol</td>
                    <td className="p-3.5 text-emerald-400 font-bold">100% (Local P2P)</td>
                  </tr>
                  <tr>
                    <td className="p-3.5 font-bold text-slate-200">Berty Messenger</td>
                    <td className="p-3.5">Go + React Native + WeshNetwork</td>
                    <td className="p-3.5">BLE + IPFS / Libp2p</td>
                    <td className="p-3.5 text-amber-400">High (~150 MB)</td>
                    <td className="p-3.5">IPFS Libp2p Mesh</td>
                    <td className="p-3.5 text-emerald-400 font-bold">100% (BLE Mesh)</td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
