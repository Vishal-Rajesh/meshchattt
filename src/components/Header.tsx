import React from 'react';
import { Github, LogOut, RefreshCw, Sparkles, Radio, Layers } from 'lucide-react';
import { GitHubUser } from '../types';

interface HeaderProps {
  user: GitHubUser | null;
  connected: boolean;
  clientIdConfigured: boolean;
  mainView: 'mesh-study' | 'github-repos';
  onSelectView: (view: 'mesh-study' | 'github-repos') => void;
  onConnect: () => void;
  onLogout: () => void;
  onRefresh: () => void;
  isRefreshing: boolean;
  onOpenSetup: () => void;
}

export const Header: React.FC<HeaderProps> = ({
  user,
  connected,
  clientIdConfigured,
  mainView,
  onSelectView,
  onConnect,
  onLogout,
  onRefresh,
  isRefreshing,
  onOpenSetup,
}) => {
  return (
    <header className="sticky top-0 z-40 w-full bg-slate-950/90 backdrop-blur-md border-b border-slate-800">
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between gap-4">
        {/* Brand and Navigation Tabs */}
        <div className="flex items-center gap-6">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-xl bg-slate-900 border border-slate-800 text-slate-100 shadow-inner">
              <Github className="w-6 h-6" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h1 className="font-bold text-slate-100 text-lg leading-none">Mesh & GitHub Hub</h1>
                <span className="px-2 py-0.5 text-[10px] font-semibold tracking-wide uppercase rounded-full bg-indigo-500/10 text-indigo-400 border border-indigo-500/20">
                  Study & Dev
                </span>
              </div>
            </div>
          </div>

          {/* Main Top Nav */}
          <nav className="hidden md:flex items-center gap-1 bg-slate-900/80 p-1 rounded-2xl border border-slate-800">
            <button
              onClick={() => onSelectView('mesh-study')}
              className={`px-3.5 py-1.5 rounded-xl text-xs font-bold transition-all flex items-center gap-2 cursor-pointer ${
                mainView === 'mesh-study'
                  ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/30'
                  : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/60'
              }`}
            >
              <Radio className="w-3.5 h-3.5 text-emerald-400" />
              <span>MeshChat Study</span>
            </button>
            <button
              onClick={() => onSelectView('github-repos')}
              className={`px-3.5 py-1.5 rounded-xl text-xs font-bold transition-all flex items-center gap-2 cursor-pointer ${
                mainView === 'github-repos'
                  ? 'bg-indigo-600 text-white shadow-md shadow-indigo-600/30'
                  : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/60'
              }`}
            >
              <Layers className="w-3.5 h-3.5 text-cyan-400" />
              <span>Connected Repositories</span>
            </button>
          </nav>
        </div>

        {/* Status and Action Buttons */}
        <div className="flex items-center gap-3">
          {connected && user ? (
            <div className="flex items-center gap-3">
              <div className="flex items-center gap-2 bg-slate-900 border border-slate-800 px-3 py-1.5 rounded-full text-xs">
                <img
                  src={user.avatar_url}
                  alt={user.login}
                  className="w-5 h-5 rounded-full object-cover ring-1 ring-emerald-500/50"
                />
                <span className="font-semibold text-slate-200 hidden sm:inline">@{user.login}</span>
                <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
              </div>

              <button
                onClick={onRefresh}
                disabled={isRefreshing}
                className="p-2 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-slate-400 hover:text-slate-200 transition-colors cursor-pointer"
                title="Refresh Data"
              >
                <RefreshCw className={`w-4 h-4 ${isRefreshing ? 'animate-spin text-indigo-400' : ''}`} />
              </button>

              <button
                onClick={onLogout}
                className="p-2 rounded-xl bg-slate-900 hover:bg-red-950/40 border border-slate-800 hover:border-red-500/30 text-slate-400 hover:text-red-400 transition-colors cursor-pointer flex items-center gap-1.5 text-xs font-medium"
                title="Disconnect Account"
              >
                <LogOut className="w-4 h-4" />
                <span className="hidden lg:inline">Disconnect</span>
              </button>
            </div>
          ) : (
            <div className="flex items-center gap-2">
              <button
                onClick={onOpenSetup}
                className="px-3 py-1.5 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-slate-300 text-xs font-medium transition-colors flex items-center gap-1.5 cursor-pointer"
              >
                <Sparkles className="w-3.5 h-3.5 text-amber-400" />
                <span className="hidden sm:inline">OAuth Setup</span>
              </button>

              <button
                onClick={onConnect}
                className="px-3.5 py-1.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white font-semibold text-xs transition-all shadow-md shadow-indigo-600/20 flex items-center gap-2 cursor-pointer"
              >
                <Github className="w-3.5 h-3.5" />
                <span>Connect GitHub</span>
              </button>
            </div>
          )}
        </div>
      </div>

      {/* Mobile Sub-Navigation Bar */}
      <div className="flex md:hidden items-center justify-around border-t border-slate-800/80 bg-slate-950 px-4 py-2 text-xs">
        <button
          onClick={() => onSelectView('mesh-study')}
          className={`flex items-center gap-1.5 font-bold py-1 px-3 rounded-lg ${
            mainView === 'mesh-study' ? 'text-indigo-400 bg-indigo-950/40' : 'text-slate-400'
          }`}
        >
          <Radio className="w-3.5 h-3.5" />
          <span>MeshChat Study</span>
        </button>
        <button
          onClick={() => onSelectView('github-repos')}
          className={`flex items-center gap-1.5 font-bold py-1 px-3 rounded-lg ${
            mainView === 'github-repos' ? 'text-indigo-400 bg-indigo-950/40' : 'text-slate-400'
          }`}
        >
          <Layers className="w-3.5 h-3.5" />
          <span>Connected Repos</span>
        </button>
      </div>
    </header>
  );
};
