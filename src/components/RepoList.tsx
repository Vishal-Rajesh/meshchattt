import React, { useState, useMemo } from 'react';
import {
  Search,
  Star,
  GitFork,
  Circle,
  ExternalLink,
  Lock,
  Globe2,
  AlertCircle,
  Clock,
  ArrowUpDown,
  Filter,
} from 'lucide-react';
import { GitHubRepo } from '../types';

interface RepoListProps {
  repos: GitHubRepo[];
  isLoading: boolean;
  onSelectRepo: (repo: GitHubRepo) => void;
  selectedRepoId?: number;
}

const LANGUAGE_COLORS: Record<string, string> = {
  TypeScript: '#3178c6',
  JavaScript: '#f1e05a',
  Python: '#3572A5',
  HTML: '#e34c26',
  CSS: '#563d7c',
  Rust: '#dea584',
  Go: '#00ADD8',
  Java: '#b07219',
  C: '#555555',
  'C++': '#f34b7d',
  'C#': '#178600',
  PHP: '#4F5D95',
  Ruby: '#701516',
  Swift: '#F05138',
  Kotlin: '#A97BFF',
  Dart: '#00B4AB',
  Shell: '#89e051',
  Vue: '#41b883',
};

export const RepoList: React.FC<RepoListProps> = ({
  repos,
  isLoading,
  onSelectRepo,
  selectedRepoId,
}) => {
  const [search, setSearch] = useState('');
  const [sortKey, setSortKey] = useState<'pushed_at' | 'stargazers_count' | 'forks_count' | 'name'>('pushed_at');
  const [selectedLanguage, setSelectedLanguage] = useState<string>('all');

  // Languages present in the repo list
  const availableLanguages = useMemo(() => {
    const langs = new Set<string>();
    repos.forEach((r) => {
      if (r.language) langs.add(r.language);
    });
    return Array.from(langs).sort();
  }, [repos]);

  const filteredRepos = useMemo(() => {
    return repos
      .filter((repo) => {
        const matchesSearch =
          repo.name.toLowerCase().includes(search.toLowerCase()) ||
          (repo.description && repo.description.toLowerCase().includes(search.toLowerCase()));
        const matchesLang = selectedLanguage === 'all' || repo.language === selectedLanguage;
        return matchesSearch && matchesLang;
      })
      .sort((a, b) => {
        if (sortKey === 'pushed_at') {
          return new Date(b.pushed_at).getTime() - new Date(a.pushed_at).getTime();
        }
        if (sortKey === 'stargazers_count') {
          return b.stargazers_count - a.stargazers_count;
        }
        if (sortKey === 'forks_count') {
          return b.forks_count - a.forks_count;
        }
        return a.name.localeCompare(b.name);
      });
  }, [repos, search, sortKey, selectedLanguage]);

  return (
    <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
        <div>
          <h3 className="text-lg font-bold text-slate-100 flex items-center gap-2">
            <span>Repositories</span>
            <span className="px-2 py-0.5 text-xs font-semibold rounded-full bg-slate-800 text-slate-300">
              {filteredRepos.length}
            </span>
          </h3>
          <p className="text-xs text-slate-400">Explore, search, and analyze your GitHub repositories</p>
        </div>

        {/* Filters and Controls */}
        <div className="flex flex-wrap items-center gap-2">
          {/* Search bar */}
          <div className="relative flex-1 sm:w-64">
            <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-slate-500" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search repositories..."
              className="w-full pl-9 pr-4 py-2 bg-slate-950 border border-slate-800 rounded-xl text-xs text-slate-200 placeholder-slate-500 focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500"
            />
          </div>

          {/* Sort dropdown */}
          <div className="relative">
            <select
              value={sortKey}
              onChange={(e: any) => setSortKey(e.target.value)}
              className="px-3 py-2 bg-slate-950 border border-slate-800 rounded-xl text-xs text-slate-300 focus:outline-none focus:border-indigo-500 cursor-pointer appearance-none pr-8"
            >
              <option value="pushed_at">Recently Updated</option>
              <option value="stargazers_count">Most Stars</option>
              <option value="forks_count">Most Forks</option>
              <option value="name">Repository Name</option>
            </select>
            <ArrowUpDown className="w-3.5 h-3.5 absolute right-2.5 top-1/2 -translate-y-1/2 text-slate-500 pointer-events-none" />
          </div>

          {/* Language filter */}
          {availableLanguages.length > 0 && (
            <div className="relative">
              <select
                value={selectedLanguage}
                onChange={(e) => setSelectedLanguage(e.target.value)}
                className="px-3 py-2 bg-slate-950 border border-slate-800 rounded-xl text-xs text-slate-300 focus:outline-none focus:border-indigo-500 cursor-pointer appearance-none pr-8"
              >
                <option value="all">All Languages</option>
                {availableLanguages.map((lang) => (
                  <option key={lang} value={lang}>
                    {lang}
                  </option>
                ))}
              </select>
              <Filter className="w-3.5 h-3.5 absolute right-2.5 top-1/2 -translate-y-1/2 text-slate-500 pointer-events-none" />
            </div>
          )}
        </div>
      </div>

      {isLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {[1, 2, 3, 4].map((i) => (
            <div
              key={i}
              className="h-32 bg-slate-950/60 rounded-xl border border-slate-800/60 animate-pulse p-4"
            />
          ))}
        </div>
      ) : filteredRepos.length === 0 ? (
        <div className="py-12 text-center bg-slate-950/40 rounded-xl border border-slate-800/50">
          <p className="text-slate-400 text-sm">No repositories found matching your filters.</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {filteredRepos.map((repo) => {
            const isSelected = selectedRepoId === repo.id;
            const langColor = repo.language ? LANGUAGE_COLORS[repo.language] || '#8b949e' : '#8b949e';
            const updatedDate = new Date(repo.pushed_at).toLocaleDateString('en-US', {
              month: 'short',
              day: 'numeric',
              year: 'numeric',
            });

            return (
              <div
                key={repo.id}
                onClick={() => onSelectRepo(repo)}
                className={`group p-4 rounded-xl border transition-all cursor-pointer flex flex-col justify-between ${
                  isSelected
                    ? 'bg-indigo-950/30 border-indigo-500/60 ring-1 ring-indigo-500/30'
                    : 'bg-slate-950/60 hover:bg-slate-950 border-slate-800/80 hover:border-slate-700'
                }`}
              >
                <div>
                  <div className="flex items-start justify-between gap-2 mb-2">
                    <h4 className="font-bold text-slate-100 text-sm group-hover:text-indigo-400 transition-colors flex items-center gap-1.5 truncate">
                      {repo.fork ? (
                        <GitFork className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                      ) : (
                        <span className="w-2 h-2 rounded-full bg-indigo-400 shrink-0" />
                      )}
                      <span className="truncate">{repo.name}</span>
                    </h4>

                    <span className="px-2 py-0.5 text-[10px] font-semibold rounded-full bg-slate-900 border border-slate-800 text-slate-400 flex items-center gap-1 shrink-0">
                      {repo.private ? (
                        <>
                          <Lock className="w-2.5 h-2.5 text-amber-400" />
                          <span>Private</span>
                        </>
                      ) : (
                        <>
                          <Globe2 className="w-2.5 h-2.5 text-slate-400" />
                          <span>Public</span>
                        </>
                      )}
                    </span>
                  </div>

                  {repo.description && (
                    <p className="text-slate-400 text-xs line-clamp-2 mb-4 leading-relaxed">
                      {repo.description}
                    </p>
                  )}
                </div>

                <div className="flex items-center justify-between gap-4 pt-3 border-t border-slate-800/60 text-xs text-slate-400 mt-2">
                  <div className="flex items-center gap-3">
                    {repo.language && (
                      <div className="flex items-center gap-1.5">
                        <span
                          className="w-2.5 h-2.5 rounded-full shrink-0"
                          style={{ backgroundColor: langColor }}
                        />
                        <span>{repo.language}</span>
                      </div>
                    )}

                    <div className="flex items-center gap-1 text-slate-400 hover:text-amber-400 transition-colors">
                      <Star className="w-3.5 h-3.5 text-amber-400/80" />
                      <span>{repo.stargazers_count}</span>
                    </div>

                    <div className="flex items-center gap-1 text-slate-400">
                      <GitFork className="w-3.5 h-3.5 text-slate-500" />
                      <span>{repo.forks_count}</span>
                    </div>
                  </div>

                  <div className="flex items-center gap-1 text-[11px] text-slate-500 shrink-0">
                    <Clock className="w-3 h-3" />
                    <span>Updated {updatedDate}</span>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};
