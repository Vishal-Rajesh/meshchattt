import React, { useState, useEffect, useCallback, useRef } from 'react';
import { Header, MainView } from './components/Header';
import { UserProfile } from './components/UserProfile';
import { RepoList } from './components/RepoList';
import { RepoDetail } from './components/RepoDetail';
import { ActivityFeed } from './components/ActivityFeed';
import { SetupGuide } from './components/SetupGuide';
import { MeshChatStudy } from './components/MeshChatStudy';
import { LiveMessenger } from './components/LiveMessenger';
import { LiveFileShare } from './components/LiveFileShare';
import { FlutterProjectExplorer } from './components/FlutterProjectExplorer';
import { useMeshSocket } from './hooks/useMeshSocket';
import { GitHubUser, GitHubRepo, AuthStatus } from './types';
import { RefreshCw, AlertCircle } from 'lucide-react';

export default function App() {
  const [mainView, setMainView] = useState<MainView>('messenger');
  const [authStatus, setAuthStatus] = useState<AuthStatus | null>(null);
  const [loadingAuth, setLoadingAuth] = useState(true);
  const [user, setUser] = useState<GitHubUser | null>(null);
  const [repos, setRepos] = useState<GitHubRepo[]>([]);
  const [loadingRepos, setLoadingRepos] = useState(false);
  const [selectedRepo, setSelectedRepo] = useState<GitHubRepo | null>(null);
  const [showSetup, setShowSetup] = useState(false);
  const [activeTab, setActiveTab] = useState<'repos' | 'activity'>('repos');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  // Kept strictly in JS memory (never localStorage) as iframe cookie fallback
  const memoryTokenRef = useRef<string | null>(null);
  const [authToken, setAuthToken] = useState<string | null>(null);

  const mesh = useMeshSocket();

  const authFetch = useCallback((url: string, init: RequestInit = {}) => {
    const headers = new Headers(init.headers);
    if (memoryTokenRef.current) {
      headers.set('Authorization', `Bearer ${memoryTokenRef.current}`);
    }
    return fetch(url, { ...init, headers });
  }, []);

  const fetchRepos = useCallback(async () => {
    setLoadingRepos(true);
    try {
      const res = await authFetch('/api/github/repos');
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.error || `Failed to load repositories (${res.status})`);
      }
      const data = await res.json();
      setRepos(Array.isArray(data) ? data : []);
    } catch (err: any) {
      setErrorMessage(err?.message || 'Error loading repositories from GitHub.');
    } finally {
      setLoadingRepos(false);
    }
  }, [authFetch]);

  const checkAuth = useCallback(
    async (background = false) => {
      if (!background) setLoadingAuth(true);
      try {
        const res = await authFetch('/api/auth/status');
        const data: AuthStatus = await res.json();
        setAuthStatus(data);

        if (data.connected && data.user) {
          setUser(data.user);
          fetchRepos();
        } else {
          setUser(null);
          setRepos([]);
          setSelectedRepo(null);
        }
      } catch {
        setErrorMessage('Could not reach local backend server.');
      } finally {
        if (!background) setLoadingAuth(false);
      }
    },
    [authFetch, fetchRepos]
  );

  useEffect(() => {
    checkAuth(false);
  }, [checkAuth]);

  // Listen for OAuth popup completion & redeem one-time exchangeCode
  useEffect(() => {
    const handleMessage = async (event: MessageEvent) => {
      const origin = event.origin;
      if (!origin.endsWith('.run.app') && !origin.includes('localhost') && origin !== window.location.origin) {
        return;
      }
      if (event.data?.type === 'OAUTH_AUTH_SUCCESS') {
        if (event.data.exchangeCode) {
          try {
            const res = await fetch('/api/auth/exchange', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ exchangeCode: event.data.exchangeCode }),
            });
            if (res.ok) {
              const payload = await res.json();
              if (payload.token) {
                memoryTokenRef.current = payload.token;
                setAuthToken(payload.token);
              }
            }
          } catch {
            // Fall back to cookie check
          }
        }
        await checkAuth(true);
        setShowSetup(false);
      }
    };

    window.addEventListener('message', handleMessage);
    return () => window.removeEventListener('message', handleMessage);
  }, [checkAuth]);

  const handleConnectOAuth = async () => {
    try {
      setErrorMessage(null);
      const res = await fetch('/api/auth/github/url');
      if (!res.ok) {
        const errorData = await res.json();
        throw new Error(errorData.error || 'Failed to generate OAuth URL');
      }

      const { url } = await res.json();
      const authWindow = window.open(url, 'oauth_github_popup', 'width=600,height=700');

      if (!authWindow) {
        setErrorMessage(
          'Popup was blocked by your browser. Allow popups for this site or authenticate using a Personal Access Token below.'
        );
        setMainView('github-repos');
        setShowSetup(true);
      }
    } catch (err: any) {
      setErrorMessage(err.message || 'Failed to start OAuth flow.');
    }
  };

  const handleTokenSubmit = async (token: string) => {
    setErrorMessage(null);
    const res = await fetch('/api/auth/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ token }),
    });

    if (!res.ok) {
      const err = await res.json();
      throw new Error(err.error || 'Invalid token');
    }

    const data = await res.json();
    if (data.token) {
      memoryTokenRef.current = data.token;
      setAuthToken(data.token);
    }

    await checkAuth(true);
    setShowSetup(false);
  };

  const handleLogout = async () => {
    memoryTokenRef.current = null;
    setAuthToken(null);
    await fetch('/api/auth/logout', { method: 'POST' });
    setUser(null);
    setRepos([]);
    setSelectedRepo(null);
    checkAuth(true);
  };

  return (
    <div className="min-h-screen bg-[#090D16] text-slate-100 flex flex-col selection:bg-emerald-500 selection:text-white">
      <Header
        user={user}
        connected={Boolean(authStatus?.connected)}
        mainView={mainView}
        onSelectView={(v) => {
          setMainView(v);
          if (v === 'github-repos') {
            setShowSetup(!authStatus?.connected);
          }
        }}
        onConnect={() => {
          setMainView('github-repos');
          setShowSetup(true);
        }}
        onLogout={handleLogout}
      />

      {errorMessage && (
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 mt-4 w-full">
          <div className="p-4 bg-red-950/50 border border-red-500/40 rounded-xl text-red-200 text-sm flex items-center justify-between gap-3">
            <div className="flex items-center gap-2">
              <AlertCircle className="w-5 h-5 text-red-400 shrink-0" />
              <span>{errorMessage}</span>
            </div>
            <button
              type="button"
              onClick={() => setErrorMessage(null)}
              className="text-xs text-red-300 hover:text-white font-semibold cursor-pointer"
            >
              Dismiss
            </button>
          </div>
        </div>
      )}

      <main className="flex-1 max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 w-full space-y-8">
        {mainView === 'messenger' && (
          <LiveMessenger
            wsConnected={mesh.wsConnected}
            selfId={mesh.selfId}
            callsign={mesh.callsign}
            isOffline={mesh.isOffline}
            peers={mesh.peers}
            messages={mesh.messages}
            unreadCounts={mesh.unreadCounts}
            onMarkRead={mesh.markRead}
            onUpdateCallsign={mesh.updateCallsign}
            onToggleOffline={mesh.toggleOffline}
            onSendMessage={mesh.sendMessage}
            onSendFile={mesh.sendFile}
          />
        )}

        {mainView === 'file-share' && (
          <LiveFileShare
            wsConnected={mesh.wsConnected}
            selfId={mesh.selfId}
            peers={mesh.peers}
            files={mesh.files}
            fileError={mesh.fileError}
            onClearError={() => mesh.setFileError(null)}
            onSendFile={mesh.sendFile}
          />
        )}

        {mainView === 'flutter-app' && <FlutterProjectExplorer />}

        {mainView === 'mesh-study' && <MeshChatStudy authToken={authToken} />}

        {mainView === 'github-repos' &&
          (loadingAuth ? (
            <div className="flex flex-col items-center justify-center py-24 gap-4">
              <RefreshCw className="w-7 h-7 text-emerald-400 animate-spin" />
              <p className="text-slate-400 text-sm">Verifying GitHub authentication...</p>
            </div>
          ) : authStatus && (!authStatus.connected || showSetup) ? (
            <div>
              <SetupGuide
                callbackUrl={authStatus.callbackUrl}
                appUrl={authStatus.appUrl}
                clientIdConfigured={authStatus.clientIdConfigured}
                onTokenSubmit={handleTokenSubmit}
                onOAuthConnect={handleConnectOAuth}
              />

              {authStatus.connected && user && (
                <div className="text-center mt-4">
                  <button
                    type="button"
                    onClick={() => setShowSetup(false)}
                    className="text-xs text-slate-400 hover:text-slate-200 underline cursor-pointer"
                  >
                    Return to Repositories
                  </button>
                </div>
              )}
            </div>
          ) : user ? (
            <div className="space-y-8">
              <UserProfile user={user} />

              {selectedRepo && (
                <RepoDetail
                  repo={selectedRepo}
                  authToken={authToken}
                  onClose={() => setSelectedRepo(null)}
                />
              )}

              <div className="flex items-center justify-between gap-4 border-b border-slate-800 pb-3">
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => setActiveTab('repos')}
                    className={`min-h-[40px] px-4 font-semibold text-sm rounded-xl transition-colors cursor-pointer ${
                      activeTab === 'repos'
                        ? 'bg-emerald-600 text-white'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
                    }`}
                  >
                    Repositories ({repos.length})
                  </button>
                  <button
                    type="button"
                    onClick={() => setActiveTab('activity')}
                    className={`min-h-[40px] px-4 font-semibold text-sm rounded-xl transition-colors cursor-pointer ${
                      activeTab === 'activity'
                        ? 'bg-emerald-600 text-white'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
                    }`}
                  >
                    Activity Feed
                  </button>
                </div>

                <button
                  type="button"
                  onClick={() => {
                    checkAuth(true);
                    fetchRepos();
                  }}
                  className="min-h-[40px] px-3.5 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-medium text-slate-300 inline-flex items-center gap-2 cursor-pointer"
                >
                  <RefreshCw className={`w-3.5 h-3.5 ${loadingRepos ? 'animate-spin' : ''}`} />
                  <span>Sync</span>
                </button>
              </div>

              {activeTab === 'repos' ? (
                <RepoList
                  repos={repos}
                  isLoading={loadingRepos}
                  onSelectRepo={(repo) => setSelectedRepo(repo)}
                  selectedRepoId={selectedRepo?.id}
                />
              ) : (
                <ActivityFeed user={user} authToken={authToken} />
              )}
            </div>
          ) : null)}
      </main>

      <footer className="border-t border-slate-800/80 bg-[#090D16] py-6 mt-12 text-xs text-slate-500">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 flex flex-col sm:flex-row items-center justify-between gap-4">
          <span>MeshChat Off-Grid &amp; Flutter Major Project</span>
          <span>WebSocket Mesh Relay · Hybrid File Sharing · GitHub OAuth 2.0</span>
        </div>
      </footer>
    </div>
  );
}
