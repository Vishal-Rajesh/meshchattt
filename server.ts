import express from 'express';
import path from 'path';
import { createServer as createViteServer } from 'vite';

const app = express();
const PORT = 3000;

app.use(express.json());

// Helper to parse cookies
function getCookies(cookieHeader?: string): Record<string, string> {
  const list: Record<string, string> = {};
  if (!cookieHeader) return list;
  cookieHeader.split(';').forEach((cookie) => {
    const parts = cookie.split('=');
    const name = parts.shift()?.trim();
    if (name) {
      list[name] = decodeURIComponent(parts.join('='));
    }
  });
  return list;
}

// Get clean redirect URI
function getRedirectUri(): string {
  const baseUrl = process.env.APP_URL?.replace(/\/$/, '') || 'http://localhost:3000';
  return `${baseUrl}/auth/callback`;
}

// API Routes
app.get('/api/health', (req, res) => {
  res.json({ status: 'ok' });
});

// Auth Status check
app.get('/api/auth/status', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const clientIdConfigured = Boolean(process.env.GITHUB_CLIENT_ID && process.env.GITHUB_CLIENT_SECRET);
  const appUrl = process.env.APP_URL?.replace(/\/$/, '') || 'http://localhost:3000';
  const callbackUrl = `${appUrl}/auth/callback`;

  if (!token) {
    return res.json({
      connected: false,
      clientIdConfigured,
      callbackUrl,
      appUrl,
    });
  }

  try {
    // Validate token with GitHub API
    const userRes = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: `Bearer ${token}`,
        'User-Agent': 'AI-Studio-GitHub-App',
        Accept: 'application/vnd.github.v3+json',
      },
    });

    if (userRes.ok) {
      const user = await userRes.json();
      return res.json({
        connected: true,
        user,
        clientIdConfigured,
        callbackUrl,
        appUrl,
      });
    } else {
      // Invalid or expired token
      res.setHeader('Set-Cookie', 'gh_token=; Path=/; HttpOnly; Secure; SameSite=None; Max-Age=0');
      return res.json({
        connected: false,
        clientIdConfigured,
        callbackUrl,
        appUrl,
        error: 'Token expired or invalid',
      });
    }
  } catch (err: any) {
    return res.json({
      connected: false,
      clientIdConfigured,
      callbackUrl,
      appUrl,
      error: err?.message || 'Failed to verify token',
    });
  }
});

// OAuth Authorization URL endpoint
app.get('/api/auth/github/url', (req, res) => {
  const clientId = process.env.GITHUB_CLIENT_ID;
  if (!clientId) {
    return res.status(400).json({ error: 'GITHUB_CLIENT_ID is not set in environment variables.' });
  }

  const redirectUri = getRedirectUri();
  const scope = 'read:user repo user:email';

  const params = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    scope,
  });

  const authUrl = `https://github.com/login/oauth/authorize?${params.toString()}`;
  res.json({ url: authUrl, redirectUri });
});

// Allow manual token submission (for Personal Access Token fallback)
app.post('/api/auth/token', async (req, res) => {
  const { token } = req.body;
  if (!token || typeof token !== 'string') {
    return res.status(400).json({ error: 'Token is required' });
  }

  try {
    const userRes = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: `Bearer ${token}`,
        'User-Agent': 'AI-Studio-GitHub-App',
        Accept: 'application/vnd.github.v3+json',
      },
    });

    if (!userRes.ok) {
      return res.status(401).json({ error: 'Invalid GitHub token' });
    }

    const user = await userRes.json();

    res.setHeader('Set-Cookie', `gh_token=${encodeURIComponent(token)}; Path=/; HttpOnly; Secure; SameSite=None; Max-Age=2592000`);
    res.json({ success: true, user });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'Failed to validate token' });
  }
});

// OAuth Callback handler (handles both /auth/callback and /auth/github/callback)
const callbackHandler = async (req: express.Request, res: express.Response) => {
  const code = req.query.code as string;
  const error = req.query.error as string;

  if (error || !code) {
    return res.send(`
      <!DOCTYPE html>
      <html>
        <head><title>Authentication Failed</title></head>
        <body style="font-family: sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #0f172a; color: #f8fafc;">
          <div style="text-align: center; padding: 2rem; background: #1e293b; border-radius: 12px; max-width: 400px;">
            <h2 style="color: #ef4444; margin-bottom: 1rem;">Authentication Failed</h2>
            <p>${error || 'No authorization code received'}</p>
            <script>
              setTimeout(() => window.close(), 3000);
            </script>
          </div>
        </body>
      </html>
    `);
  }

  const clientId = process.env.GITHUB_CLIENT_ID;
  const clientSecret = process.env.GITHUB_CLIENT_SECRET;
  const redirectUri = getRedirectUri();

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
      throw new Error(tokenData.error_description || tokenData.error || 'Failed to exchange code for access token');
    }

    const token = tokenData.access_token;

    res.setHeader('Set-Cookie', `gh_token=${encodeURIComponent(token)}; Path=/; HttpOnly; Secure; SameSite=None; Max-Age=2592000`);

    res.send(`
      <!DOCTYPE html>
      <html>
        <head><title>Authentication Successful</title></head>
        <body style="font-family: system-ui, -apple-system, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #0d1117; color: #c9d1d9;">
          <div style="text-align: center; padding: 2rem; background: #161b22; border: 1px solid #30363d; border-radius: 12px; max-width: 420px; box-shadow: 0 10px 25px rgba(0,0,0,0.5);">
            <div style="width: 48px; height: 48px; background: #238636; border-radius: 50%; display: flex; align-items: center; justify-content: center; margin: 0 auto 1rem;">
              <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" style="color: white;"><polyline points="20 6 9 17 4 12"></polyline></svg>
            </div>
            <h2 style="color: #f0f6fc; margin-bottom: 0.5rem; font-size: 1.25rem;">Connected to GitHub!</h2>
            <p style="color: #8b949e; font-size: 0.9rem; margin-bottom: 1rem;">Closing window and returning to application...</p>
            <script>
              if (window.opener) {
                window.opener.postMessage({ type: 'OAUTH_AUTH_SUCCESS' }, '*');
                setTimeout(() => window.close(), 1000);
              } else {
                window.location.href = '/';
              }
            </script>
          </div>
        </body>
      </html>
    `);
  } catch (err: any) {
    res.send(`
      <!DOCTYPE html>
      <html>
        <head><title>Authentication Error</title></head>
        <body style="font-family: system-ui, -apple-system, sans-serif; display: flex; align-items: center; justify-content: center; height: 100vh; background: #0d1117; color: #c9d1d9;">
          <div style="text-align: center; padding: 2rem; background: #161b22; border: 1px solid #da3633; border-radius: 12px; max-width: 420px;">
            <h2 style="color: #f85149; margin-bottom: 0.5rem;">OAuth Error</h2>
            <p style="color: #8b949e; font-size: 0.9rem;">${err?.message || 'Error completing OAuth flow'}</p>
          </div>
        </body>
      </html>
    `);
  }
};

app.get(['/auth/callback', '/auth/callback/', '/auth/github/callback', '/auth/github/callback/'], callbackHandler);

// Logout route
app.post('/api/auth/logout', (req, res) => {
  res.setHeader('Set-Cookie', 'gh_token=; Path=/; HttpOnly; Secure; SameSite=None; Max-Age=0');
  res.json({ success: true });
});

// Proxy GitHub API helper (supports both authenticated token and unauthenticated public requests)
async function proxyGitHubApi(endpoint: string, token?: string, queryParams: Record<string, string> = {}) {
  const url = new URL(`https://api.github.com${endpoint}`);
  Object.entries(queryParams).forEach(([k, v]) => {
    if (v) url.searchParams.append(k, v);
  });

  const headers: Record<string, string> = {
    'User-Agent': 'AI-Studio-MeshChat-App',
    Accept: 'application/vnd.github.v3+json',
  };

  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const response = await fetch(url.toString(), { headers });

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`GitHub API error (${response.status}): ${errorText}`);
  }

  return response.json();
}

// GitHub API Proxy Routes
app.get('/api/github/user', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  if (!token) return res.status(401).json({ error: 'Not authenticated with GitHub' });

  try {
    const data = await proxyGitHubApi('/user', token);
    res.json(data);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repos', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  if (!token) return res.status(401).json({ error: 'Not authenticated with GitHub' });

  const sort = (req.query.sort as string) || 'updated';
  const per_page = (req.query.per_page as string) || '30';
  const type = (req.query.type as string) || 'all';

  try {
    const data = await proxyGitHubApi('/user/repos', token, { sort, per_page, type });
    res.json(data);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/search/repos', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const q = (req.query.q as string) || 'mesh chat';
  const sort = (req.query.sort as string) || 'stars';
  const per_page = (req.query.per_page as string) || '15';

  try {
    const data = await proxyGitHubApi('/search/repositories', token, { q, sort, per_page });
    res.json(data);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/events', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const username = req.query.username as string;
  if (!username) return res.status(400).json({ error: 'Username required' });

  try {
    const data = await proxyGitHubApi(`/users/${username}/events`, token, { per_page: '20' });
    res.json(data);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;

  try {
    const repoData = await proxyGitHubApi(`/repos/${owner}/${repo}`, token);
    res.json(repoData);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo/contents/:path(*)?', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;
  const itemPath = req.params.path || '';

  try {
    const data = await proxyGitHubApi(`/repos/${owner}/${repo}/contents/${itemPath}`, token);
    res.json(data);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo/commits', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;

  try {
    const commits = await proxyGitHubApi(`/repos/${owner}/${repo}/commits`, token, { per_page: '15' });
    res.json(commits);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo/issues', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;

  try {
    const issues = await proxyGitHubApi(`/repos/${owner}/${repo}/issues`, token, { state: 'all', per_page: '15' });
    res.json(issues);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo/releases', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;

  try {
    const releases = await proxyGitHubApi(`/repos/${owner}/${repo}/releases`, token, { per_page: '10' });
    res.json(releases);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/github/repo/:owner/:repo/readme', async (req, res) => {
  const cookies = getCookies(req.headers.cookie);
  const token = cookies.gh_token;
  const { owner, repo } = req.params;

  try {
    const readme = await proxyGitHubApi(`/repos/${owner}/${repo}/readme`, token);
    res.json(readme);
  } catch (err: any) {
    res.status(500).json({ error: err.message });
  }
});

// Vite server setup for dev / static serving for prod
async function startServer() {
  if (process.env.NODE_ENV !== 'production') {
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const distPath = path.join(process.cwd(), 'dist');
    app.use(express.static(distPath));
    app.get('*', (req, res) => {
      res.sendFile(path.join(distPath, 'index.html'));
    });
  }

  app.listen(PORT, '0.0.0.0', () => {
    console.log(`Server running on http://0.0.0.0:${PORT}`);
  });
}

startServer();
