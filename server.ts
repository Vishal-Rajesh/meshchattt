import 'dotenv/config';
import crypto from 'crypto';
import express from 'express';
import fs from 'fs';
import http from 'http';
import path from 'path';
import { createServer as createViteServer } from 'vite';
import { WebSocket, WebSocketServer } from 'ws';

const app = express();
const PORT = 3000;
const FLUTTER_ROOT = path.resolve(process.cwd(), 'flutter_app');

app.set('trust proxy', 1);
app.use(express.json({ limit: '1mb' }));

// --- In-memory OAuth state & one-time handoff codes ---
const oauthStates = new Map<string, number>(); // state -> expiresAt
const oneTimeExchanges = new Map<string, { token: string; expiresAt: number }>();

function pruneAuthMaps() {
  const now = Date.now();
  for (const [k, exp] of oauthStates.entries()) {
    if (exp < now) oauthStates.delete(k);
  }
  for (const [k, v] of oneTimeExchanges.entries()) {
    if (v.expiresAt < now) oneTimeExchanges.delete(k);
  }
}

// --- Helper: parse cookies ---
function getCookies(cookieHeader?: string): Record<string, string> {
  const list: Record<string, string> = {};
  if (!cookieHeader) return list;
  cookieHeader.split(';').forEach((cookie) => {
    const idx = cookie.indexOf('=');
    if (idx > 0) {
      const name = cookie.slice(0, idx).trim();
      const val = cookie.slice(idx + 1).trim();
      if (name) {
        try {
          list[name] = decodeURIComponent(val);
        } catch {
          list[name] = val;
        }
      }
    }
  });
  return list;
}

function getAuthToken(req: express.Request): string | undefined {
  const authHeader = req.headers.authorization;
  if (authHeader && authHeader.startsWith('Bearer ')) {
    const bearer = authHeader.slice(7).trim();
    if (bearer) return bearer;
  }
  const cookies = getCookies(req.headers.cookie);
  return cookies.gh_token;
}

function isHttpsRequest(req: express.Request): boolean {
  const proto = (req.headers['x-forwarded-proto'] as string) || '';
  return req.secure || proto.includes('https') || (process.env.APP_URL || '').startsWith('https://');
}

function setTokenCookie(req: express.Request, res: express.Response, token: string) {
  const secure = isHttpsRequest(req);
  const parts = [
    `gh_token=${encodeURIComponent(token)}`,
    'Path=/',
    'HttpOnly',
    'Max-Age=2592000',
    secure ? 'SameSite=None' : 'SameSite=Lax',
  ];
  if (secure) {
    parts.push('Secure', 'Partitioned');
  }
  res.setHeader('Set-Cookie', parts.join('; '));
}

function clearTokenCookie(req: express.Request, res: express.Response) {
  const secure = isHttpsRequest(req);
  const parts = [
    'gh_token=',
    'Path=/',
    'HttpOnly',
    'Max-Age=0',
    secure ? 'SameSite=None' : 'SameSite=Lax',
  ];
  if (secure) {
    parts.push('Secure', 'Partitioned');
  }
  res.setHeader('Set-Cookie', parts.join('; '));
}

function getAppUrl(req?: express.Request): string {
  if (process.env.APP_URL) {
    return process.env.APP_URL.replace(/\/$/, '');
  }
  if (req) {
    const host = (req.headers['x-forwarded-host'] as string) || req.headers.host;
    const proto = (req.headers['x-forwarded-proto'] as string) || 'http';
    if (host) return `${proto}://${host}`.replace(/\/$/, '');
  }
  return `http://localhost:${PORT}`;
}

function getRedirectUri(req?: express.Request): string {
  return `${getAppUrl(req)}/auth/callback`;
}

// --- Health Route ---
app.get('/api/health', (_req, res) => {
  res.json({ status: 'ok' });
});

// --- Auth Status ---
app.get('/api/auth/status', async (req, res) => {
  const token = getAuthToken(req);
  const clientIdConfigured = Boolean(process.env.GITHUB_CLIENT_ID && process.env.GITHUB_CLIENT_SECRET);
  const appUrl = getAppUrl(req);
  const callbackUrl = getRedirectUri(req);

  if (!token) {
    return res.json({ connected: false, clientIdConfigured, callbackUrl, appUrl });
  }

  try {
    const userRes = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: `Bearer ${token}`,
        'User-Agent': 'MeshChat-GitHub-Hub',
        Accept: 'application/vnd.github.v3+json',
      },
    });

    if (userRes.ok) {
      const user = await userRes.json();
      return res.json({ connected: true, user, clientIdConfigured, callbackUrl, appUrl });
    }

    clearTokenCookie(req, res);
    return res.json({
      connected: false,
      clientIdConfigured,
      callbackUrl,
      appUrl,
      error: 'GitHub session expired or token invalid.',
    });
  } catch (err: any) {
    return res.json({
      connected: false,
      clientIdConfigured,
      callbackUrl,
      appUrl,
      error: err?.message || 'Failed to verify GitHub token.',
    });
  }
});

// --- OAuth Authorization URL ---
app.get('/api/auth/github/url', (req, res) => {
  const clientId = process.env.GITHUB_CLIENT_ID;
  if (!clientId) {
    return res.status(400).json({ error: 'GITHUB_CLIENT_ID is not configured on the server.' });
  }

  pruneAuthMaps();
  const state = crypto.randomBytes(24).toString('hex');
  oauthStates.set(state, Date.now() + 10 * 60 * 1000);

  const redirectUri = getRedirectUri(req);
  const scope = 'read:user repo user:email';

  const params = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    scope,
    state,
  });

  const authUrl = `https://github.com/login/oauth/authorize?${params.toString()}`;
  res.json({ url: authUrl, redirectUri });
});

// --- One-time popup-to-iframe exchange (fallback when 3P cookies are blocked) ---
app.post('/api/auth/exchange', async (req, res) => {
  pruneAuthMaps();
  const { exchangeCode } = req.body || {};
  if (!exchangeCode || typeof exchangeCode !== 'string') {
    return res.status(400).json({ error: 'Missing exchange code.' });
  }

  const entry = oneTimeExchanges.get(exchangeCode);
  oneTimeExchanges.delete(exchangeCode);
  if (!entry || entry.expiresAt < Date.now()) {
    return res.status(401).json({ error: 'Exchange code expired or invalid.' });
  }

  try {
    const userRes = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: `Bearer ${entry.token}`,
        'User-Agent': 'MeshChat-GitHub-Hub',
        Accept: 'application/vnd.github.v3+json',
      },
    });
    if (!userRes.ok) {
      return res.status(401).json({ error: 'GitHub rejected the exchanged token.' });
    }
    const user = await userRes.json();
    setTokenCookie(req, res, entry.token);
    return res.json({ success: true, token: entry.token, user });
  } catch (err: any) {
    return res.status(500).json({ error: err?.message || 'Failed to complete OAuth exchange.' });
  }
});

// --- Personal Access Token Fallback ---
app.post('/api/auth/token', async (req, res) => {
  const { token } = req.body || {};
  if (!token || typeof token !== 'string') {
    return res.status(400).json({ error: 'Token is required.' });
  }

  try {
    const userRes = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: `Bearer ${token.trim()}`,
        'User-Agent': 'MeshChat-GitHub-Hub',
        Accept: 'application/vnd.github.v3+json',
      },
    });

    if (!userRes.ok) {
      return res.status(401).json({ error: 'Invalid GitHub Personal Access Token.' });
    }

    const user = await userRes.json();
    setTokenCookie(req, res, token.trim());
    res.json({ success: true, token: token.trim(), user });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to validate token.' });
  }
});

// --- OAuth Callback ---
const callbackHandler = async (req: express.Request, res: express.Response) => {
  const code = req.query.code as string;
  const state = req.query.state as string;
  const error = req.query.error as string;

  if (error || !code) {
    return res.status(400).send(`
      <!DOCTYPE html>
      <html>
        <head><title>Authentication Failed</title></head>
        <body style="font-family: system-ui, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #090d16; color: #f8fafc;">
          <div style="text-align: center; padding: 2rem; background: #111827; border: 1px solid #334155; border-radius: 12px; max-width: 400px;">
            <h2 style="color: #f87171; margin-bottom: 0.75rem;">Authentication Failed</h2>
            <p style="color: #94a3b8; font-size: 0.9rem;">${String(error || 'No authorization code received').replace(/[<>&"]/g, '')}</p>
            <script>setTimeout(() => window.close(), 2500);</script>
          </div>
        </body>
      </html>
    `);
  }

  pruneAuthMaps();
  const stateExpiry = state ? oauthStates.get(state) : undefined;
  if (state) oauthStates.delete(state);
  if (!state || !stateExpiry || stateExpiry < Date.now()) {
    return res.status(400).send(`
      <!DOCTYPE html>
      <html>
        <head><title>Invalid OAuth State</title></head>
        <body style="font-family: system-ui, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #090d16; color: #f8fafc;">
          <div style="text-align: center; padding: 2rem; background: #111827; border: 1px solid #334155; border-radius: 12px; max-width: 400px;">
            <h2 style="color: #f87171; margin-bottom: 0.75rem;">Session Verification Failed</h2>
            <p style="color: #94a3b8; font-size: 0.9rem;">OAuth state expired or mismatched. Please close this window and retry.</p>
          </div>
        </body>
      </html>
    `);
  }

  const clientId = process.env.GITHUB_CLIENT_ID;
  const clientSecret = process.env.GITHUB_CLIENT_SECRET;
  const redirectUri = getRedirectUri(req);

  try {
    const tokenRes = await fetch('https://github.com/login/oauth/access_token', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        client_id: clientId,
        client_secret: clientSecret,
        code,
        redirect_uri: redirectUri,
      }),
    });

    const tokenData = await tokenRes.json();
    if (tokenData.error || !tokenData.access_token) {
      throw new Error(tokenData.error_description || tokenData.error || 'Failed to exchange code for token');
    }

    const token = tokenData.access_token as string;
    setTokenCookie(req, res, token);

    const exchangeCode = crypto.randomBytes(24).toString('hex');
    oneTimeExchanges.set(exchangeCode, { token, expiresAt: Date.now() + 60 * 1000 });

    res.send(`
      <!DOCTYPE html>
      <html>
        <head><title>Connected to GitHub</title></head>
        <body style="font-family: system-ui, -apple-system, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #090d16; color: #e2e8f0;">
          <div style="text-align: center; padding: 2rem; background: #111827; border: 1px solid #1e293b; border-radius: 16px; max-width: 400px;">
            <h2 style="color: #10b981; margin-bottom: 0.5rem; font-size: 1.25rem;">Connected to GitHub</h2>
            <p style="color: #94a3b8; font-size: 0.9rem;">Returning to MeshChat...</p>
            <script>
              const payload = { type: 'OAUTH_AUTH_SUCCESS', exchangeCode: ${JSON.stringify(exchangeCode)} };
              if (window.opener) {
                window.opener.postMessage(payload, '*');
                setTimeout(() => window.close(), 700);
              } else {
                window.location.href = '/';
              }
            </script>
          </div>
        </body>
      </html>
    `);
  } catch (err: any) {
    const safeMsg = String(err?.message || 'Error completing OAuth flow').replace(/[<>&"]/g, '');
    res.status(500).send(`
      <!DOCTYPE html>
      <html>
        <head><title>OAuth Error</title></head>
        <body style="font-family: system-ui, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #090d16; color: #e2e8f0;">
          <div style="text-align: center; padding: 2rem; background: #111827; border: 1px solid #7f1d1d; border-radius: 16px; max-width: 420px;">
            <h2 style="color: #f87171; margin-bottom: 0.5rem;">OAuth Error</h2>
            <p style="color: #94a3b8; font-size: 0.9rem;">${safeMsg}</p>
          </div>
        </body>
      </html>
    `);
  }
};

app.get(['/auth/callback', '/auth/callback/', '/auth/github/callback', '/auth/github/callback/'], callbackHandler);

// --- Logout ---
app.post('/api/auth/logout', (req, res) => {
  clearTokenCookie(req, res);
  res.json({ success: true });
});

// --- GitHub API Proxy Helper ---
class GitHubApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

async function proxyGitHubApi(endpoint: string, token?: string, queryParams: Record<string, string> = {}) {
  const url = new URL(`https://api.github.com${endpoint}`);
  Object.entries(queryParams).forEach(([k, v]) => {
    if (v) url.searchParams.append(k, v);
  });

  const headers: Record<string, string> = {
    'User-Agent': 'MeshChat-GitHub-Hub',
    Accept: 'application/vnd.github.v3+json',
  };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const response = await fetch(url.toString(), { headers });
  if (!response.ok) {
    const remaining = response.headers.get('x-ratelimit-remaining');
    const reset = response.headers.get('x-ratelimit-reset');
    if (response.status === 403 && remaining === '0') {
      const resetTime = reset ? new Date(Number(reset) * 1000).toLocaleTimeString() : 'shortly';
      throw new GitHubApiError(
        429,
        `GitHub unauthenticated rate limit reached (resets around ${resetTime}). Connect your GitHub account for 5,000 req/hr.`
      );
    }
    const text = await response.text();
    let msg = `GitHub API error (${response.status})`;
    try {
      const parsed = JSON.parse(text);
      if (parsed.message) msg = parsed.message;
    } catch {
      // keep fallback
    }
    throw new GitHubApiError(response.status, msg);
  }
  return response.json();
}

function handleGitHubError(res: express.Response, err: any) {
  const status = err instanceof GitHubApiError ? err.status : 500;
  res.status(status).json({ error: err?.message || 'GitHub API request failed.' });
}

// --- GitHub API Routes ---
app.get('/api/github/user', async (req, res) => {
  const token = getAuthToken(req);
  if (!token) return res.status(401).json({ error: 'Not authenticated with GitHub.' });
  try {
    res.json(await proxyGitHubApi('/user', token));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repos', async (req, res) => {
  const token = getAuthToken(req);
  if (!token) return res.status(401).json({ error: 'Not authenticated with GitHub.' });
  const sort = (req.query.sort as string) || 'updated';
  const per_page = (req.query.per_page as string) || '30';
  const type = (req.query.type as string) || 'all';
  try {
    res.json(await proxyGitHubApi('/user/repos', token, { sort, per_page, type }));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/search/repos', async (req, res) => {
  const token = getAuthToken(req);
  const q = (req.query.q as string) || 'meshchat';
  const sort = (req.query.sort as string) || 'stars';
  const per_page = (req.query.per_page as string) || '15';
  try {
    res.json(await proxyGitHubApi('/search/repositories', token, { q, sort, per_page }));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/events', async (req, res) => {
  const token = getAuthToken(req);
  const username = req.query.username as string;
  if (!username) return res.status(400).json({ error: 'Username required.' });
  try {
    res.json(await proxyGitHubApi(`/users/${encodeURIComponent(username)}/events`, token, { per_page: '20' }));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  try {
    res.json(await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}`, token));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo/contents/:path(*)?', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  const itemPath = req.params.path || '';
  try {
    res.json(await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/contents/${itemPath}`, token));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo/commits', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  try {
    res.json(
      await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/commits`, token, {
        per_page: '15',
      })
    );
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo/issues', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  try {
    res.json(
      await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/issues`, token, {
        state: 'all',
        per_page: '15',
      })
    );
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo/releases', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  try {
    res.json(
      await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases`, token, {
        per_page: '10',
      })
    );
  } catch (err) {
    handleGitHubError(res, err);
  }
});

app.get('/api/github/repo/:owner/:repo/readme', async (req, res) => {
  const token = getAuthToken(req);
  const { owner, repo } = req.params;
  try {
    res.json(await proxyGitHubApi(`/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/readme`, token));
  } catch (err) {
    handleGitHubError(res, err);
  }
});

// --- Flutter Project Source Code Reader ---
interface FlutterSourceFile {
  path: string;
  content: string;
  size: number;
}

function collectFlutterFiles(dir: string, out: FlutterSourceFile[] = []): FlutterSourceFile[] {
  if (!fs.existsSync(dir)) return out;
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const full = path.resolve(dir, entry.name);
    if (!full.startsWith(FLUTTER_ROOT + path.sep)) continue;
    if (entry.isDirectory()) {
      collectFlutterFiles(full, out);
    } else if (entry.isFile()) {
      const rel = path.relative(FLUTTER_ROOT, full).replace(/\\/g, '/');
      const content = fs.readFileSync(full, 'utf8');
      out.push({ path: rel, content, size: Buffer.byteLength(content, 'utf8') });
    }
  }
  return out.sort((a, b) => a.path.localeCompare(b.path));
}

app.get('/api/flutter/files', (_req, res) => {
  try {
    const files = collectFlutterFiles(FLUTTER_ROOT);
    res.json({ root: 'flutter_app', files });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Unable to read Flutter project files.' });
  }
});

app.get('/MeshChat_Working_Mechanism_and_Technical_Concepts.pdf', (_req, res) => {
  const pdfPath = path.resolve(process.cwd(), 'public/MeshChat_Working_Mechanism_and_Technical_Concepts.pdf');
  if (!fs.existsSync(pdfPath)) {
    return res.status(404).send('PDF not found');
  }
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader(
    'Content-Disposition',
    'attachment; filename="MeshChat - Working Mechanism and Technical Concepts.pdf"'
  );
  return res.sendFile(pdfPath);
});

// ============================================================================
// REAL-TIME MESH RELAY (WebSockets on /ws — Server-Authoritative State)
// ============================================================================
interface MeshPeerState {
  id: string;
  callsign: string;
  role: string;
  battery: number;
  snr: number;
  hopsAway: number;
  online: boolean;
  lastSeen: number;
}

interface MeshMessageRecord {
  id: string;
  packetId: string;
  senderId: string;
  senderCallsign: string;
  channel: string;
  targetId: string | null;
  body: string;
  hopLimit: number;
  hopsUsed: number;
  wantAck: boolean;
  ackStatus: 'acked' | 'relayed' | 'queued';
  timestamp: number;
}

interface StoredFileTransfer {
  id: string;
  fileName: string;
  mimeType: string;
  sizeBytes: number;
  sha256: string;
  senderId: string;
  senderCallsign: string;
  targetId: string | null;
  targetCallsign: string | null;
  mode: 'hybrid' | 'pure-lora';
  totalChunks: number;
  chunks: string[]; // base64 slices
  timestamp: number;
}

const seedPeers: MeshPeerState[] = [
  {
    id: 'RELAY-BRAVO',
    callsign: 'Bravo Relay',
    role: 'relay',
    battery: 88,
    snr: 9.4,
    hopsAway: 1,
    online: true,
    lastSeen: Date.now(),
  },
  {
    id: 'ROUTER-CHARLIE',
    callsign: 'Charlie Repeater',
    role: 'router',
    battery: 99,
    snr: 11.2,
    hopsAway: 1,
    online: true,
    lastSeen: Date.now(),
  },
];

const connectedSockets = new Map<WebSocket, string>(); // ws -> peerId
const peersMap = new Map<string, MeshPeerState>(seedPeers.map((p) => [p.id, p]));
const messageHistory: MeshMessageRecord[] = [
  {
    id: 'msg-seed-1',
    packetId: 'PKT-1042',
    senderId: 'RELAY-BRAVO',
    senderCallsign: 'Bravo Relay',
    channel: '#LongFast',
    targetId: null,
    body: 'Relay beacon active. Ready for 1-to-1 private messages, channels, and file sharing.',
    hopLimit: 3,
    hopsUsed: 1,
    wantAck: true,
    ackStatus: 'acked',
    timestamp: Date.now() - 120_000,
  },
];
const storeAndForwardQueue = new Map<string, MeshMessageRecord[]>(); // targetId -> queued msgs
const activeFiles = new Map<string, StoredFileTransfer>();

function broadcastAll(payload: unknown) {
  const encoded = JSON.stringify(payload);
  for (const client of connectedSockets.keys()) {
    if (client.readyState === WebSocket.OPEN) {
      client.send(encoded);
    }
  }
}

function deliverToPeers(targetId: string | null, senderId: string, payload: unknown) {
  if (!targetId) {
    broadcastAll(payload);
    return;
  }
  const encoded = JSON.stringify(payload);
  for (const [client, peerId] of connectedSockets.entries()) {
    if (client.readyState === WebSocket.OPEN && (peerId === targetId || peerId === senderId)) {
      client.send(encoded);
    }
  }
}

function getAllPeers(): MeshPeerState[] {
  return Array.from(peersMap.values()).sort((a, b) => b.lastSeen - a.lastSeen);
}

function attachWebSocketRelay(server: http.Server) {
  const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 16 * 1024 * 1024 });

  wss.on('connection', (ws) => {
    let assignedPeerId = `NODE-${crypto.randomBytes(2).toString('hex').toUpperCase()}`;
    connectedSockets.set(ws, assignedPeerId);

    const sendSync = () => {
      const visibleMessages = messageHistory.filter(
        (m) => !m.targetId || m.senderId === assignedPeerId || m.targetId === assignedPeerId
      );
      const visibleFiles = Array.from(activeFiles.values())
        .filter((f) => !f.targetId || f.senderId === assignedPeerId || f.targetId === assignedPeerId)
        .map((f) => ({
          id: f.id,
          fileName: f.fileName,
          mimeType: f.mimeType,
          sizeBytes: f.sizeBytes,
          sha256: f.sha256,
          senderId: f.senderId,
          senderCallsign: f.senderCallsign,
          targetId: f.targetId,
          targetCallsign: f.targetCallsign,
          mode: f.mode,
          totalChunks: f.totalChunks,
          receivedChunks: f.chunks.filter(Boolean).length,
          timestamp: f.timestamp,
        }));

      ws.send(
        JSON.stringify({
          type: 'state:sync',
          selfId: assignedPeerId,
          peers: getAllPeers(),
          messages: visibleMessages,
          files: visibleFiles,
        })
      );
    };

    sendSync();

    ws.on('message', (raw) => {
      try {
        const msg = JSON.parse(raw.toString());
        if (!msg || typeof msg.type !== 'string') return;

        if (msg.type === 'peer:join' || msg.type === 'peer:update') {
          const requestedId = typeof msg.id === 'string' && msg.id.trim() ? msg.id.trim().slice(0, 32) : assignedPeerId;
          const idChanged = msg.type === 'peer:join' && requestedId !== assignedPeerId;
          if (idChanged) {
            peersMap.delete(assignedPeerId);
            assignedPeerId = requestedId;
            connectedSockets.set(ws, assignedPeerId);
          }
          const existing = peersMap.get(assignedPeerId);
          const peer: MeshPeerState = {
            id: assignedPeerId,
            callsign: String(msg.callsign || existing?.callsign || assignedPeerId).slice(0, 28),
            role: String(msg.role || existing?.role || 'mobile').slice(0, 16),
            battery: typeof msg.battery === 'number' ? Math.max(1, Math.min(100, msg.battery)) : existing?.battery ?? 96,
            snr: typeof msg.snr === 'number' ? msg.snr : existing?.snr ?? 10.2,
            hopsAway: existing?.hopsAway ?? 0,
            online: typeof msg.online === 'boolean' ? msg.online : true,
            lastSeen: Date.now(),
          };
          peersMap.set(assignedPeerId, peer);
          if (idChanged) {
            sendSync();
          }
          broadcastAll({ type: 'peers:updated', peers: getAllPeers() });

          // Flush Store-and-Forward queue if peer is now online
          if (peer.online) {
            const queued = storeAndForwardQueue.get(assignedPeerId);
            if (queued && queued.length > 0) {
              storeAndForwardQueue.delete(assignedPeerId);
              for (const qMsg of queued) {
                qMsg.ackStatus = 'acked';
                qMsg.hopsUsed = Math.min(qMsg.hopLimit, 2);
                deliverToPeers(qMsg.targetId, qMsg.senderId, { type: 'message:received', message: qMsg });
              }
            }
          }
          return;
        }

        if (msg.type === 'message:send') {
          const body = String(msg.body || '').trim().slice(0, 400);
          if (!body) return;
          const senderPeer = peersMap.get(assignedPeerId);
          const targetId = typeof msg.targetId === 'string' && msg.targetId.trim() ? msg.targetId.trim() : null;
          const targetPeer = targetId ? peersMap.get(targetId) : undefined;
          const hopLimit = Math.max(1, Math.min(7, Number(msg.hopLimit) || 3));
          const wantAck = Boolean(msg.wantAck ?? true);

          let ackStatus: MeshMessageRecord['ackStatus'] = wantAck ? 'acked' : 'relayed';
          if (targetId && (!targetPeer || !targetPeer.online)) {
            ackStatus = 'queued';
          }

          const record: MeshMessageRecord = {
            id: `msg-${Date.now()}-${crypto.randomBytes(2).toString('hex')}`,
            packetId: String(msg.packetId || `PKT-${Math.floor(1000 + Math.random() * 9000)}`).slice(0, 16),
            senderId: assignedPeerId,
            senderCallsign: String(msg.senderCallsign || senderPeer?.callsign || assignedPeerId).slice(0, 28),
            channel: targetId ? 'DM' : String(msg.channel || '#LongFast').slice(0, 24),
            targetId,
            body,
            hopLimit,
            hopsUsed: ackStatus === 'queued' ? 1 : Math.min(hopLimit, targetId ? 2 : 1),
            wantAck,
            ackStatus,
            timestamp: Date.now(),
          };

          messageHistory.push(record);
          if (messageHistory.length > 200) messageHistory.shift();

          if (ackStatus === 'queued' && targetId) {
            const list = storeAndForwardQueue.get(targetId) || [];
            list.push(record);
            storeAndForwardQueue.set(targetId, list);
          }

          deliverToPeers(targetId, assignedPeerId, { type: 'message:received', message: record });
          return;
        }

        if (msg.type === 'file:manifest') {
          const sizeBytes = Number(msg.sizeBytes) || 0;
          if (sizeBytes <= 0 || sizeBytes > 10 * 1024 * 1024) return;
          const totalChunks = Math.max(1, Math.min(2000, Number(msg.totalChunks) || 1));
          const id = String(msg.id || `FILE-${Date.now()}`).slice(0, 48);
          const targetId = typeof msg.targetId === 'string' && msg.targetId.trim() ? msg.targetId.trim() : null;
          const targetPeer = targetId ? peersMap.get(targetId) : undefined;
          const targetCallsign = targetId
            ? String(msg.targetCallsign || targetPeer?.callsign || 'Direct Peer').slice(0, 28)
            : null;

          const transfer: StoredFileTransfer = {
            id,
            fileName: String(msg.fileName || 'shared.bin').replace(/[/\\]/g, '_').slice(0, 120),
            mimeType: String(msg.mimeType || 'application/octet-stream').slice(0, 80),
            sizeBytes,
            sha256: String(msg.sha256 || '').slice(0, 64),
            senderId: assignedPeerId,
            senderCallsign: String(msg.senderCallsign || peersMap.get(assignedPeerId)?.callsign || assignedPeerId).slice(0, 28),
            targetId,
            targetCallsign,
            mode: msg.mode === 'pure-lora' ? 'pure-lora' : 'hybrid',
            totalChunks,
            chunks: new Array(totalChunks).fill(''),
            timestamp: Date.now(),
          };
          activeFiles.set(id, transfer);
          if (activeFiles.size > 15) {
            const oldestKey = activeFiles.keys().next().value;
            if (oldestKey) activeFiles.delete(oldestKey);
          }
          deliverToPeers(targetId, assignedPeerId, {
            ...msg,
            id,
            senderId: assignedPeerId,
            senderCallsign: transfer.senderCallsign,
            targetId,
            targetCallsign,
          });
          return;
        }

        if (msg.type === 'file:chunk') {
          const id = String(msg.id || '');
          const index = Number(msg.index);
          const transfer = activeFiles.get(id);
          if (!transfer || Number.isNaN(index) || index < 0 || index >= transfer.totalChunks) return;
          if (typeof msg.data !== 'string') return;
          transfer.chunks[index] = msg.data;
          deliverToPeers(transfer.targetId, transfer.senderId, { type: 'file:chunk', id, index, data: msg.data });
        }
      } catch (err) {
        console.error('WebSocket message handling error:', err);
      }
    });

    ws.on('close', () => {
      connectedSockets.delete(ws);
      const peer = peersMap.get(assignedPeerId);
      if (peer && !assignedPeerId.startsWith('RELAY-') && !assignedPeerId.startsWith('ROUTER-')) {
        peer.online = false;
        peer.lastSeen = Date.now();
        broadcastAll({ type: 'peers:updated', peers: getAllPeers() });
      }
    });
  });
}

// Download endpoint for reassembled files relayed through the mesh
app.get('/api/mesh/files/:id', (req, res) => {
  const transfer = activeFiles.get(req.params.id);
  if (!transfer) {
    return res.status(404).json({ error: 'File transfer not found or expired.' });
  }
  const buffers = transfer.chunks.filter(Boolean).map((b64) => Buffer.from(b64, 'base64'));
  const full = Buffer.concat(buffers);
  res.setHeader('Content-Type', transfer.mimeType);
  res.setHeader('Content-Disposition', `attachment; filename="${transfer.fileName}"`);
  res.send(full);
});

// --- Start Server ---
async function startServer() {
  const server = http.createServer(app);
  attachWebSocketRelay(server);

  if (process.env.NODE_ENV !== 'production') {
    const vite = await createViteServer({
      server: { middlewareMode: true, hmr: false },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const distPath = path.join(process.cwd(), 'dist');
    app.use(express.static(distPath));
    app.get('*', (_req, res) => {
      res.sendFile(path.join(distPath, 'index.html'));
    });
  }

  server.listen(PORT, '0.0.0.0', () => {
    console.log(`Server running on http://0.0.0.0:${PORT}`);
  });
}

startServer();
