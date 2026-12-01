import React, { useState, useEffect, useCallback } from 'react';
import { Header } from './components/Header';
import { UserProfile } from './components/UserProfile';
import { RepoList } from './components/RepoList';
import { RepoDetail } from './components/RepoDetail';
import { ActivityFeed } from './components/ActivityFeed';
import { SetupGuide } from './components/SetupGuide';
import { MeshChatStudy } from './components/MeshChatStudy';
import { GitHubUser, GitHubRepo, AuthStatus } from './types';
import { Github, Sparkles, RefreshCw, AlertCircle, Radio, Layers } from 'lucide-react';

export default function App() {
  const [mainView, setMainView] = useState<'mesh-study' | 'github-repos'>('mesh-study');
  const [authStatus, setAuthStatus] = useState<AuthStatus | null>(null);
  const [loadingAuth, setLoadingAuth] = useState(true);
  const [user, setUser] = useState<GitHubUser | null>(null);
  const [repos, setRepos] = useState<GitHubRepo[]>([]);
  const [loadingRepos, setLoadingRepos] = useState(false);
  const [selectedRepo, setSelectedRepo] = useState<GitHubRepo | null>(null);
  const [showSetup, setShowSetup] = useState(false);
  const [activeTab, setActiveTab] = useState<'repos' | 'activity'>('repos');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  // Check auth status
  const checkAuth = useCallback(async () => {
    setLoadingAuth(true);
    try {
      const res = await fetch('/api/auth/status');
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
    } catch (err: any) {
      console.error('Failed to check auth status:', err);
      setErrorMessage('Could not connect to local server backend.');
    } finally {
      setLoadingAuth(false);
    }
  }, []);

  // Fetch repositories
  const fetchRepos = async () => {
    setLoadingRepos(true);
    try {
      const res = await fetch('/api/github/repos');
      if (res.ok) {
        const data = await res.json();
        setRepos(Array.isArray(data) ? data : []);
      } else {
        console.error('Failed to fetch repositories');
      }
    } catch (err) {
      console.error('Error loading repos:', err);
    } finally {
      setLoadingRepos(false);
    }
  };

  useEffect(() => {
    checkAuth();
  }, [checkAuth]);

  // Listen for OAuth success message from popup window
  useEffect(() => {
    const handleMessage = (event: MessageEvent) => {
      const origin = event.origin;
      // Validate origin is from AI Studio preview or localhost
      if (!origin.endsWith('.run.app') && !origin.includes('localhost') && origin !== window.location.origin) {
        return;
      }
      if (event.data?.type === 'OAUTH_AUTH_SUCCESS') {
        checkAuth();
        setShowSetup(false);
      }
    };

    window.addEventListener('message', handleMessage);
    return () => window.removeEventListener('message', handleMessage);
  }, [checkAuth]);

  // Trigger OAuth popup flow
  const handleConnectOAuth = async () => {
    try {
      setErrorMessage(null);
      const res = await fetch('/api/auth/github/url');
      if (!res.ok) {
        const errorData = await res.json();
        throw new Error(errorData.error || 'Failed to generate OAuth URL');
      }

      const { url } = await res.json();

      // Open OAuth provider URL directly in popup
      const authWindow = window.open(url, 'oauth_github_popup', 'width=600,height=700');

      if (!authWindow) {
        alert('Please allow popups for this site to complete GitHub authentication.');
      }
    } catch (err: any) {
      setErrorMessage(err.message || 'Failed to start OAuth flow.');
    }
  };

  // Submit Personal Access Token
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

    await checkAuth();
    setShowSetup(false);
  };

  // Handle Logout
  const handleLogout = async () => {
    await fetch('/api/auth/logout', { method: 'POST' });
    setUser(null);
    setRepos([]);
    setSelectedRepo(null);
    checkAuth();
  };

  return (
    <div className="min-h-screen bg-slate-950 text-slate-100 flex flex-col font-sans selection:bg-indigo-500 selection:text-white">
      {/* Header Navigation */}
      <Header
        user={user}
        connected={Boolean(authStatus?.connected)}
        clientIdConfigured={Boolean(authStatus?.clientIdConfigured)}
        mainView={mainView}
        onSelectView={(v) => {
          setMainView(v);
          if (v === 'github-repos' && !authStatus?.connected) {
            setShowSetup(true);
          }
        }}
        onConnect={() => {
          setMainView('github-repos');
          setShowSetup(true);
        }}
        onLogout={handleLogout}
        onRefresh={() => {
          checkAuth();
          if (authStatus?.connected) fetchRepos();
        }}
        isRefreshing={loadingAuth || loadingRepos}
        onOpenSetup={() => {
          setMainView('github-repos');
          setShowSetup(!showSetup);
        }}
      />

      {/* Error alert toast */}
      {errorMessage && (
        <div className="max-w-7xl mx-auto px-4 mt-4 w-full">
          <div className="p-4 bg-red-950/60 border border-red-500/40 rounded-xl text-red-200 text-sm flex items-center justify-between gap-3">
            <div className="flex items-center gap-2">
              <AlertCircle className="w-5 h-5 text-red-400 shrink-0" />
              <span>{errorMessage}</span>
            </div>
            <button
              onClick={() => setErrorMessage(null)}
              className="text-xs text-red-400 hover:text-red-200 font-semibold uppercase tracking-wider"
            >
              Dismiss
            </button>
          </div>
        </div>
      )}

      {/* Main Container */}
      <main className="flex-1 max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 w-full space-y-8">
        {mainView === 'mesh-study' ? (
          <MeshChatStudy />
        ) : loadingAuth ? (
          <div className="flex flex-col items-center justify-center py-24 gap-4">
            <RefreshCw className="w-8 h-8 text-indigo-400 animate-spin" />
            <p className="text-slate-400 text-sm">Verifying GitHub Authentication...</p>
          </div>
        ) : authStatus && (!authStatus.connected || showSetup) ? (
          <div>
            {/* Display Setup Guide when disconnected or explicitly opened */}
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
                  onClick={() => setShowSetup(false)}
                  className="text-xs text-slate-400 hover:text-slate-200 underline cursor-pointer"
                >
                  Return to Dashboard
                </button>
              </div>
            )}
          </div>
        ) : user ? (
          <div className="space-y-8">
            {/* User Profile Card */}
            <UserProfile user={user} />

            {/* Selected Repo Modal / Drawer view */}
            {selectedRepo && (
              <RepoDetail
                repo={selectedRepo}
                onClose={() => setSelectedRepo(null)}
              />
            )}

            {/* Content Tabs */}
            <div className="flex items-center gap-4 border-b border-slate-800 pb-2">
              <button
                onClick={() => setActiveTab('repos')}
                className={`px-4 py-2 font-semibold text-sm rounded-xl transition-all cursor-pointer ${
                  activeTab === 'repos'
                    ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/20'
                    : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
                }`}
              >
                Repositories ({repos.length})
              </button>
              <button
                onClick={() => setActiveTab('activity')}
                className={`px-4 py-2 font-semibold text-sm rounded-xl transition-all cursor-pointer ${
                  activeTab === 'activity'
                    ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/20'
                    : 'text-slate-400 hover:text-slate-200 hover:bg-slate-900'
                }`}
              >
                Activity Feed
              </button>
            </div>

            {/* View Switching */}
            {activeTab === 'repos' ? (
              <RepoList
                repos={repos}
                isLoading={loadingRepos}
                onSelectRepo={(repo) => setSelectedRepo(repo)}
                selectedRepoId={selectedRepo?.id}
              />
            ) : (
              <ActivityFeed user={user} />
            )}
          </div>
        ) : null}
      </main>

      {/* Footer */}
      <footer className="border-t border-slate-800/80 bg-slate-950 py-6 mt-12 text-center text-xs text-slate-500">
        <div className="max-w-7xl mx-auto px-4 flex flex-col sm:flex-row items-center justify-between gap-4">
          <div className="flex items-center gap-2">
            <Github className="w-4 h-4 text-slate-400" />
            <span>Decentralized Mesh Protocol & GitHub Hub</span>
          </div>
          <p>LoRa mesh communication architecture study & GitHub OAuth 2.0 client.</p>
        </div>
      </footer>
    </div>
  );
}
