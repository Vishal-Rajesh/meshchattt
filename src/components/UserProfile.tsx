import React from 'react';
import {
  Users,
  FolderGit2,
  FileCode2,
  MapPin,
  Building,
  Globe,
  Mail,
  Calendar,
  ExternalLink,
  Twitter,
  Star,
  GitFork,
} from 'lucide-react';
import { GitHubUser } from '../types';

interface UserProfileProps {
  user: GitHubUser;
}

export const UserProfile: React.FC<UserProfileProps> = ({ user }) => {
  const formattedDate = new Date(user.created_at).toLocaleDateString('en-US', {
    month: 'short',
    year: 'numeric',
  });

  return (
    <div className="bg-slate-900 border border-slate-800 rounded-2xl p-6 shadow-xl">
      <div className="flex flex-col md:flex-row gap-6 items-start">
        {/* Avatar */}
        <div className="relative shrink-0">
          <img
            src={user.avatar_url}
            alt={user.login}
            className="w-24 h-24 md:w-28 md:h-28 rounded-2xl object-cover ring-2 ring-indigo-500/30 shadow-lg"
          />
          <a
            href={user.html_url}
            target="_blank"
            rel="noreferrer"
            className="absolute -bottom-2 -right-2 p-1.5 rounded-xl bg-slate-950 border border-slate-800 text-slate-300 hover:text-white hover:bg-slate-800 transition-colors"
            title="View on GitHub"
          >
            <ExternalLink className="w-4 h-4" />
          </a>
        </div>

        {/* Info */}
        <div className="flex-1 min-w-0">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-2">
            <div>
              <h2 className="text-2xl font-bold text-slate-100 tracking-tight">
                {user.name || user.login}
              </h2>
              <a
                href={user.html_url}
                target="_blank"
                rel="noreferrer"
                className="text-indigo-400 hover:text-indigo-300 font-mono text-sm inline-block"
              >
                @{user.login}
              </a>
            </div>

            <a
              href={user.html_url}
              target="_blank"
              rel="noreferrer"
              className="px-4 py-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded-xl text-xs font-semibold transition-colors inline-flex items-center gap-1.5 self-start"
            >
              <span>GitHub Profile</span>
              <ExternalLink className="w-3.5 h-3.5" />
            </a>
          </div>

          {user.bio && (
            <p className="text-slate-300 text-sm leading-relaxed mb-4">{user.bio}</p>
          )}

          {/* Details Row */}
          <div className="flex flex-wrap gap-y-2 gap-x-4 text-xs text-slate-400">
            {user.location && (
              <div className="flex items-center gap-1.5">
                <MapPin className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                <span>{user.location}</span>
              </div>
            )}
            {user.company && (
              <div className="flex items-center gap-1.5">
                <Building className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                <span>{user.company}</span>
              </div>
            )}
            {user.blog && (
              <div className="flex items-center gap-1.5">
                <Globe className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                <a
                  href={user.blog.startsWith('http') ? user.blog : `https://${user.blog}`}
                  target="_blank"
                  rel="noreferrer"
                  className="text-indigo-400 hover:underline truncate max-w-[200px]"
                >
                  {user.blog}
                </a>
              </div>
            )}
            {user.twitter_username && (
              <div className="flex items-center gap-1.5">
                <Twitter className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                <a
                  href={`https://twitter.com/${user.twitter_username}`}
                  target="_blank"
                  rel="noreferrer"
                  className="text-indigo-400 hover:underline"
                >
                  @{user.twitter_username}
                </a>
              </div>
            )}
            <div className="flex items-center gap-1.5">
              <Calendar className="w-3.5 h-3.5 text-slate-500 shrink-0" />
              <span>Joined {formattedDate}</span>
            </div>
          </div>
        </div>
      </div>

      {/* Metrics Row */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 mt-6 pt-6 border-t border-slate-800/80">
        <div className="bg-slate-950/60 p-3.5 rounded-xl border border-slate-800">
          <div className="flex items-center justify-between text-slate-400 mb-1">
            <span className="text-xs font-medium">Repositories</span>
            <FolderGit2 className="w-4 h-4 text-indigo-400" />
          </div>
          <p className="text-xl font-bold text-slate-100">{user.public_repos}</p>
        </div>

        <div className="bg-slate-950/60 p-3.5 rounded-xl border border-slate-800">
          <div className="flex items-center justify-between text-slate-400 mb-1">
            <span className="text-xs font-medium">Followers</span>
            <Users className="w-4 h-4 text-emerald-400" />
          </div>
          <p className="text-xl font-bold text-slate-100">{user.followers}</p>
        </div>

        <div className="bg-slate-950/60 p-3.5 rounded-xl border border-slate-800">
          <div className="flex items-center justify-between text-slate-400 mb-1">
            <span className="text-xs font-medium">Following</span>
            <Users className="w-4 h-4 text-purple-400" />
          </div>
          <p className="text-xl font-bold text-slate-100">{user.following}</p>
        </div>

        <div className="bg-slate-950/60 p-3.5 rounded-xl border border-slate-800">
          <div className="flex items-center justify-between text-slate-400 mb-1">
            <span className="text-xs font-medium">Public Gists</span>
            <FileCode2 className="w-4 h-4 text-amber-400" />
          </div>
          <p className="text-xl font-bold text-slate-100">{user.public_gists}</p>
        </div>
      </div>
    </div>
  );
};
