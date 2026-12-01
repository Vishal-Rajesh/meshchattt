import React, { useState, useEffect } from 'react';
import {
  GitCommit,
  GitPullRequest,
  AlertCircle,
  Star,
  PlusCircle,
  Activity,
  ExternalLink,
  Clock,
  GitBranch,
} from 'lucide-react';
import { GitHubEvent, GitHubUser } from '../types';

interface ActivityFeedProps {
  user: GitHubUser;
  authToken?: string | null;
}

export const ActivityFeed: React.FC<ActivityFeedProps> = ({ user, authToken }) => {
  const [events, setEvents] = useState<GitHubEvent[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    fetchEvents();
  }, [user.login, authToken]);

  const fetchEvents = async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await fetch(`/api/github/events?username=${encodeURIComponent(user.login)}`, {
        headers: authToken ? { Authorization: `Bearer ${authToken}` } : undefined,
      });
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.error || `Failed to load activity (${res.status})`);
      }
      const data = await res.json();
      setEvents(Array.isArray(data) ? data : []);
    } catch (err: any) {
      setError(err?.message || 'Failed to fetch GitHub activity.');
    } finally {
      setLoading(false);
    }
  };

  const renderEventIcon = (type: string) => {
    switch (type) {
      case 'PushEvent':
        return <GitCommit className="w-4 h-4 text-emerald-400" />;
      case 'PullRequestEvent':
        return <GitPullRequest className="w-4 h-4 text-purple-400" />;
      case 'WatchEvent':
        return <Star className="w-4 h-4 text-amber-400" />;
      case 'IssuesEvent':
      case 'IssueCommentEvent':
        return <AlertCircle className="w-4 h-4 text-indigo-400" />;
      case 'CreateEvent':
        return <PlusCircle className="w-4 h-4 text-blue-400" />;
      default:
        return <Activity className="w-4 h-4 text-slate-400" />;
    }
  };

  const getEventText = (event: GitHubEvent) => {
    const repoName = event.repo.name;
    switch (event.type) {
      case 'PushEvent':
        const commitCount = event.payload?.commits?.length || 1;
        return `Pushed ${commitCount} commit${commitCount > 1 ? 's' : ''} to ${repoName}`;
      case 'PullRequestEvent':
        return `${event.payload?.action || 'opened'} a pull request in ${repoName}`;
      case 'WatchEvent':
        return `Starred ${repoName}`;
      case 'IssuesEvent':
        return `${event.payload?.action || 'updated'} an issue in ${repoName}`;
      case 'CreateEvent':
        return `Created ${event.payload?.ref_type || 'repository'} in ${repoName}`;
      case 'ForkEvent':
        return `Forked ${repoName}`;
      default:
        return `Activity in ${repoName}`;
    }
  };

  return (
    <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
      <div className="flex items-center justify-between gap-4 mb-6">
        <div>
          <h3 className="text-lg font-bold text-slate-100 flex items-center gap-2">
            <Activity className="w-5 h-5 text-indigo-400" />
            <span>Recent Activity Timeline</span>
          </h3>
          <p className="text-xs text-slate-400">Live stream of your recent GitHub actions and contributions</p>
        </div>

        <button
          onClick={fetchEvents}
          disabled={loading}
          className="text-xs text-indigo-400 hover:text-indigo-300 font-medium transition-colors cursor-pointer"
        >
          {loading ? 'Updating...' : 'Refresh Activity'}
        </button>
      </div>

      {error && (
        <div className="mb-4 p-3 bg-red-950/50 border border-red-500/30 rounded-xl text-red-200 text-xs flex items-center gap-2">
          <AlertCircle className="w-4 h-4 text-red-400 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {loading ? (
        <div className="space-y-3">
          {[1, 2, 3, 4].map((i) => (
            <div key={i} className="h-14 bg-slate-950/60 rounded-xl animate-pulse" />
          ))}
        </div>
      ) : events.length === 0 ? (
        <p className="text-slate-400 text-sm py-8 text-center bg-slate-950/40 rounded-xl border border-slate-800/50">
          No recent activity events found.
        </p>
      ) : (
        <div className="space-y-3 max-h-[450px] overflow-y-auto pr-1">
          {events.map((event) => {
            const timeAgo = new Date(event.created_at).toLocaleDateString('en-US', {
              month: 'short',
              day: 'numeric',
              hour: '2-digit',
              minute: '2-digit',
            });

            return (
              <div
                key={event.id}
                className="p-3.5 bg-slate-950/60 border border-slate-800/80 rounded-xl hover:border-slate-700 transition-colors flex items-center justify-between gap-3"
              >
                <div className="flex items-center gap-3 min-w-0">
                  <div className="p-2 rounded-xl bg-slate-900 border border-slate-800 shrink-0">
                    {renderEventIcon(event.type)}
                  </div>

                  <div className="min-w-0">
                    <p className="font-semibold text-slate-200 text-xs sm:text-sm truncate">
                      {getEventText(event)}
                    </p>
                    <div className="flex items-center gap-2 text-[11px] text-slate-500 mt-0.5">
                      <Clock className="w-3 h-3" />
                      <span>{timeAgo}</span>
                    </div>
                  </div>
                </div>

                <a
                  href={`https://github.com/${event.repo.name}`}
                  target="_blank"
                  rel="noreferrer"
                  className="p-1.5 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-800 text-slate-400 hover:text-slate-200 transition-colors shrink-0"
                  title="View Repository on GitHub"
                >
                  <ExternalLink className="w-3.5 h-3.5" />
                </a>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};
