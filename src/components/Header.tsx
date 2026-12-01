import React from 'react';
import { Github } from 'lucide-react';
import { GitHubUser } from '../types';

export type MainView = 'messenger' | 'file-share' | 'flutter-app' | 'mesh-study' | 'github-repos';

interface HeaderProps {
  user: GitHubUser | null;
  connected: boolean;
  mainView: MainView;
  onSelectView: (view: MainView) => void;
  onConnect: () => void;
  onLogout: () => void;
}

const NAV_ITEMS: { id: MainView; label: string }[] = [
  { id: 'messenger', label: 'Messenger' },
  { id: 'file-share', label: 'File Share' },
  { id: 'flutter-app', label: 'Flutter App' },
  { id: 'mesh-study', label: 'Architecture' },
  { id: 'github-repos', label: 'GitHub' },
];

export const Header: React.FC<HeaderProps> = ({
  user,
  connected,
  mainView,
  onSelectView,
  onConnect,
  onLogout,
}) => {
  return (
    <header className="sticky top-0 z-40 w-full bg-[#090D16]/90 backdrop-blur-md border-b border-slate-800/80">
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between gap-8">
        {/* Zone 1: Single-line Brand Title */}
        <button
          type="button"
          onClick={() => onSelectView('messenger')}
          className="text-lg font-bold tracking-tight text-slate-100 whitespace-nowrap shrink-0 cursor-pointer hover:text-emerald-400 transition-colors"
        >
          MeshChat
        </button>

        {/* Zone 2: Concise single-line text nav links */}
        <nav className="hidden md:flex items-center gap-6 text-sm font-medium">
          {NAV_ITEMS.map((item) => {
            const active = mainView === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => onSelectView(item.id)}
                className={`py-1 whitespace-nowrap shrink-0 transition-colors cursor-pointer border-b-2 ${
                  active
                    ? 'text-emerald-400 border-emerald-400'
                    : 'text-slate-400 border-transparent hover:text-slate-100'
                }`}
              >
                {item.label}
              </button>
            );
          })}
        </nav>

        {/* Zone 3: Single Primary Action */}
        <div className="flex items-center shrink-0">
          {connected && user ? (
            <button
              type="button"
              onClick={onLogout}
              title={`Signed in as @${user.login} — Click to disconnect`}
              className="px-3.5 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-semibold text-slate-200 flex items-center gap-2 whitespace-nowrap shrink-0 cursor-pointer transition-colors"
            >
              <img
                src={user.avatar_url}
                alt={user.login}
                referrerPolicy="no-referrer"
                className="w-4 h-4 rounded-full object-cover"
              />
              <span>@{user.login}</span>
            </button>
          ) : (
            <button
              type="button"
              onClick={onConnect}
              className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white font-semibold text-xs flex items-center gap-2 whitespace-nowrap shrink-0 cursor-pointer transition-colors"
            >
              <Github className="w-3.5 h-3.5" />
              <span>Connect GitHub</span>
            </button>
          )}
        </div>
      </div>

      {/* Mobile Bottom-Friendly Sub-Nav Strip */}
      <nav className="flex md:hidden items-center justify-around border-t border-slate-800/80 bg-[#090D16] px-2 py-1">
        {NAV_ITEMS.map((item) => {
          const active = mainView === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => onSelectView(item.id)}
              className={`min-h-[40px] px-2 text-xs font-medium whitespace-nowrap shrink-0 transition-colors cursor-pointer ${
                active ? 'text-emerald-400' : 'text-slate-400'
              }`}
            >
              {item.label}
            </button>
          );
        })}
      </nav>
    </header>
  );
};
