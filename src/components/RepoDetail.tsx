import React, { useState, useEffect } from 'react';
import {
  GitCommit,
  AlertCircle,
  ExternalLink,
  Code2,
  GitBranch,
  Star,
  GitFork,
  Check,
  Copy,
  Clock,
  MessageSquare,
  FileText,
  User,
  X,
  Layers,
} from 'lucide-react';
import { GitHubRepo, GitHubCommit, GitHubIssue } from '../types';

interface RepoDetailProps {
  repo: GitHubRepo;
  authToken?: string | null;
  onClose?: () => void;
}

export const RepoDetail: React.FC<RepoDetailProps> = ({ repo, authToken, onClose }) => {
  const [activeTab, setActiveTab] = useState<'commits' | 'issues' | 'info'>('commits');
  const [commits, setCommits] = useState<GitHubCommit[]>([]);
  const [issues, setIssues] = useState<GitHubIssue[]>([]);
  const [loadingCommits, setLoadingCommits] = useState(false);
  const [loadingIssues, setLoadingIssues] = useState(false);
  const [copiedClone, setCopiedClone] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const cloneUrl = `git clone ${repo.html_url}.git`;

  const authHeaders = authToken ? { Authorization: `Bearer ${authToken}` } : undefined;

  useEffect(() => {
    fetchCommits();
    fetchIssues();
  }, [repo.full_name]);

  const fetchCommits = async () => {
    setLoadingCommits(true);
    setError(null);
    try {
      const res = await fetch(`/api/github/repo/${repo.owner.login}/${repo.name}/commits`, {
        headers: authHeaders,
      });
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.error || `Failed to load commits (${res.status})`);
      }
      const data = await res.json();
      setCommits(Array.isArray(data) ? data : []);
    } catch (err: any) {
      setError(err?.message || 'Failed to load commits');
    } finally {
      setLoadingCommits(false);
    }
  };

  const fetchIssues = async () => {
    setLoadingIssues(true);
    try {
      const res = await fetch(`/api/github/repo/${repo.owner.login}/${repo.name}/issues`, {
        headers: authHeaders,
      });
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.error || `Failed to load issues (${res.status})`);
      }
      const data = await res.json();
      setIssues(Array.isArray(data) ? data : []);
    } catch (err: any) {
      setError((prev) => prev || err?.message || 'Failed to load issues');
    } finally {
      setLoadingIssues(false);
    }
  };

  const handleCopyClone = () => {
    navigator.clipboard.writeText(cloneUrl);
    setCopiedClone(true);
    setTimeout(() => setCopiedClone(false), 2000);
  };

  return (
    <div className="bg-slate-900 border border-indigo-500/30 rounded-2xl p-6 shadow-2xl relative overflow-hidden">
      {/* Background subtle glow */}
      <div className="absolute top-0 right-0 w-64 h-64 bg-indigo-500/5 rounded-full blur-3xl pointer-events-none" />

      {/* Header */}
      <div className="flex items-start justify-between gap-4 mb-6 relative">
        <div>
          <div className="flex items-center gap-2 mb-1">
            <span className="text-xs font-mono text-indigo-400 font-semibold">{repo.owner.login}</span>
            <span className="text-slate-600">/</span>
            <h3 className="text-xl font-bold text-slate-100">{repo.name}</h3>
          </div>
          {repo.description && (
            <p className="text-slate-300 text-sm max-w-2xl">{repo.description}</p>
          )}
        </div>

        <div className="flex items-center gap-2">
          <a
            href={repo.html_url}
            target="_blank"
            rel="noreferrer"
            className="px-3 py-1.5 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded-xl text-xs font-semibold transition-colors inline-flex items-center gap-1.5"
          >
            <span>GitHub</span>
            <ExternalLink className="w-3.5 h-3.5" />
          </a>

          {onClose && (
            <button
              onClick={onClose}
              className="p-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-400 hover:text-slate-200 transition-colors"
            >
              <X className="w-4 h-4" />
            </button>
          )}
        </div>
      </div>

      {/* Clone URL box */}
      <div className="mb-6 p-3 bg-slate-950 border border-slate-800 rounded-xl flex items-center justify-between gap-3 text-xs font-mono text-slate-300">
        <div className="flex items-center gap-2 truncate">
          <Code2 className="w-4 h-4 text-indigo-400 shrink-0" />
          <span className="truncate">{cloneUrl}</span>
        </div>
        <button
          onClick={handleCopyClone}
          className="px-2.5 py-1 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded-lg transition-colors flex items-center gap-1 shrink-0 text-xs font-sans"
        >
          {copiedClone ? <Check className="w-3.5 h-3.5 text-emerald-400" /> : <Copy className="w-3.5 h-3.5" />}
          <span>{copiedClone ? 'Copied' : 'Copy'}</span>
        </button>
      </div>

      {error && (
        <div className="mb-4 p-3 bg-red-950/50 border border-red-500/30 rounded-xl text-red-200 text-xs flex items-center gap-2">
          <AlertCircle className="w-4 h-4 text-red-400 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {/* Navigation tabs */}
      <div className="flex border-b border-slate-800 mb-6 gap-6">
        <button
          onClick={() => setActiveTab('commits')}
          className={`pb-3 text-sm font-medium transition-colors relative flex items-center gap-2 cursor-pointer ${
            activeTab === 'commits' ? 'text-indigo-400 font-semibold' : 'text-slate-400 hover:text-slate-200'
          }`}
        >
          <GitCommit className="w-4 h-4" />
          <span>Recent Commits</span>
          {activeTab === 'commits' && (
            <span className="absolute bottom-0 left-0 right-0 h-0.5 bg-indigo-500 rounded-full" />
          )}
        </button>

        <button
          onClick={() => setActiveTab('issues')}
          className={`pb-3 text-sm font-medium transition-colors relative flex items-center gap-2 cursor-pointer ${
            activeTab === 'issues' ? 'text-indigo-400 font-semibold' : 'text-slate-400 hover:text-slate-200'
          }`}
        >
          <AlertCircle className="w-4 h-4" />
          <span>Issues ({issues.length})</span>
          {activeTab === 'issues' && (
            <span className="absolute bottom-0 left-0 right-0 h-0.5 bg-indigo-500 rounded-full" />
          )}
        </button>

        <button
          onClick={() => setActiveTab('info')}
          className={`pb-3 text-sm font-medium transition-colors relative flex items-center gap-2 cursor-pointer ${
            activeTab === 'info' ? 'text-indigo-400 font-semibold' : 'text-slate-400 hover:text-slate-200'
          }`}
        >
          <Layers className="w-4 h-4" />
          <span>Repository Details</span>
          {activeTab === 'info' && (
            <span className="absolute bottom-0 left-0 right-0 h-0.5 bg-indigo-500 rounded-full" />
          )}
        </button>
      </div>

      {/* Tab Contents */}
      {activeTab === 'commits' && (
        <div>
          {loadingCommits ? (
            <div className="space-y-3">
              {[1, 2, 3].map((i) => (
                <div key={i} className="h-16 bg-slate-950/60 rounded-xl animate-pulse" />
              ))}
            </div>
          ) : commits.length === 0 ? (
            <p className="text-slate-400 text-sm py-8 text-center">No recent commits found.</p>
          ) : (
            <div className="space-y-3 max-h-96 overflow-y-auto pr-1">
              {commits.map((c) => {
                const commitDate = new Date(c.commit.author.date).toLocaleDateString('en-US', {
                  month: 'short',
                  day: 'numeric',
                  hour: '2-digit',
                  minute: '2-digit',
                });

                return (
                  <div
                    key={c.sha}
                    className="p-3.5 bg-slate-950/80 border border-slate-800/80 rounded-xl hover:border-slate-700 transition-colors flex flex-col sm:flex-row sm:items-center justify-between gap-3"
                  >
                    <div className="flex items-start gap-3 min-w-0">
                      {c.author?.avatar_url ? (
                        <img
                          src={c.author.avatar_url}
                          alt={c.commit.author.name}
                          className="w-7 h-7 rounded-full object-cover shrink-0 ring-1 ring-slate-700"
                        />
                      ) : (
                        <div className="w-7 h-7 rounded-full bg-slate-800 flex items-center justify-center shrink-0 text-slate-400">
                          <User className="w-4 h-4" />
                        </div>
                      )}

                      <div className="min-w-0">
                        <p className="font-medium text-slate-100 text-xs sm:text-sm line-clamp-1">
                          {c.commit.message}
                        </p>
                        <div className="flex items-center gap-2 text-[11px] text-slate-400 mt-1">
                          <span className="font-semibold text-slate-300">
                            {c.author?.login || c.commit.author.name}
                          </span>
                          <span>•</span>
                          <span>{commitDate}</span>
                        </div>
                      </div>
                    </div>

                    <a
                      href={c.html_url}
                      target="_blank"
                      rel="noreferrer"
                      className="px-2.5 py-1 bg-slate-900 border border-slate-800 hover:border-slate-700 rounded-md font-mono text-[11px] text-indigo-300 hover:text-indigo-200 shrink-0 self-start sm:self-auto flex items-center gap-1"
                    >
                      <span>{c.sha.substring(0, 7)}</span>
                      <ExternalLink className="w-3 h-3" />
                    </a>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {activeTab === 'issues' && (
        <div>
          {loadingIssues ? (
            <div className="space-y-3">
              {[1, 2, 3].map((i) => (
                <div key={i} className="h-16 bg-slate-950/60 rounded-xl animate-pulse" />
              ))}
            </div>
          ) : issues.length === 0 ? (
            <p className="text-slate-400 text-sm py-8 text-center">No open issues found in this repository.</p>
          ) : (
            <div className="space-y-3 max-h-96 overflow-y-auto pr-1">
              {issues.map((issue) => (
                <div
                  key={issue.id}
                  className="p-3.5 bg-slate-950/80 border border-slate-800/80 rounded-xl hover:border-slate-700 transition-colors flex items-start justify-between gap-3"
                >
                  <div className="flex items-start gap-3">
                    <span
                      className={`px-2 py-0.5 text-[10px] font-bold uppercase rounded-md shrink-0 mt-0.5 ${
                        issue.state === 'open'
                          ? 'bg-emerald-500/10 text-emerald-400 border border-emerald-500/20'
                          : 'bg-purple-500/10 text-purple-400 border border-purple-500/20'
                      }`}
                    >
                      #{issue.number}
                    </span>

                    <div>
                      <a
                        href={issue.html_url}
                        target="_blank"
                        rel="noreferrer"
                        className="font-semibold text-slate-100 text-xs sm:text-sm hover:text-indigo-400 transition-colors line-clamp-1"
                      >
                        {issue.title}
                      </a>
                      <p className="text-[11px] text-slate-400 mt-1">
                        Opened by @{issue.user.login}
                      </p>
                    </div>
                  </div>

                  <div className="flex items-center gap-1 text-slate-400 text-xs shrink-0">
                    <MessageSquare className="w-3.5 h-3.5 text-slate-500" />
                    <span>{issue.comments}</span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {activeTab === 'info' && (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 text-xs">
          <div className="p-4 bg-slate-950/80 border border-slate-800 rounded-xl space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Default Branch</span>
              <span className="font-mono text-indigo-300 font-semibold flex items-center gap-1">
                <GitBranch className="w-3.5 h-3.5 text-slate-500" />
                {repo.default_branch}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">License</span>
              <span className="text-slate-200">{repo.license?.name || 'No license specified'}</span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Repository Size</span>
              <span className="text-slate-200">{Math.round(repo.size / 1024 * 10) / 10} MB</span>
            </div>
          </div>

          <div className="p-4 bg-slate-950/80 border border-slate-800 rounded-xl space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Stars</span>
              <span className="text-amber-400 font-semibold flex items-center gap-1">
                <Star className="w-3.5 h-3.5" />
                {repo.stargazers_count}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Forks</span>
              <span className="text-slate-200 font-semibold flex items-center gap-1">
                <GitFork className="w-3.5 h-3.5 text-slate-500" />
                {repo.forks_count}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Open Issues</span>
              <span className="text-slate-200">{repo.open_issues_count}</span>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
