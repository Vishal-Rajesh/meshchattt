import React, { useState } from 'react';
import { Copy, Check, ExternalLink, Key, ShieldCheck, AlertCircle, Sparkles } from 'lucide-react';

interface SetupGuideProps {
  callbackUrl: string;
  appUrl: string;
  clientIdConfigured: boolean;
  onTokenSubmit: (token: string) => Promise<void>;
  onOAuthConnect: () => void;
}

export const SetupGuide: React.FC<SetupGuideProps> = ({
  callbackUrl,
  appUrl,
  clientIdConfigured,
  onTokenSubmit,
  onOAuthConnect,
}) => {
  const [copied, setCopied] = useState(false);
  const [tokenInput, setTokenInput] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [tokenError, setTokenError] = useState<string | null>(null);
  const [activeTab, setActiveTab] = useState<'oauth' | 'pat'>('oauth');

  const handleCopy = () => {
    navigator.clipboard.writeText(callbackUrl);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };

  const handlePatSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!tokenInput.trim()) return;
    setIsSubmitting(true);
    setTokenError(null);
    try {
      await onTokenSubmit(tokenInput.trim());
    } catch (err: any) {
      setTokenError(err.message || 'Failed to authenticate with token');
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="w-full max-w-4xl mx-auto my-6 bg-slate-900 border border-slate-800 rounded-2xl overflow-hidden shadow-2xl">
      <div className="p-6 border-b border-slate-800 bg-slate-900/80 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <div className="flex items-center gap-2 text-indigo-400 font-semibold text-sm mb-1">
            <Sparkles className="w-4 h-4" />
            <span>GitHub OAuth Setup</span>
          </div>
          <h2 className="text-xl font-bold text-slate-100">Connect Your GitHub Account</h2>
        </div>

        {/* Tab selector */}
        <div className="flex bg-slate-950 p-1 rounded-lg border border-slate-800 self-start sm:self-auto">
          <button
            onClick={() => setActiveTab('oauth')}
            className={`px-3 py-1.5 text-xs font-medium rounded-md transition-all ${
              activeTab === 'oauth'
                ? 'bg-indigo-600 text-white shadow-sm'
                : 'text-slate-400 hover:text-slate-200'
            }`}
          >
            OAuth App (Recommended)
          </button>
          <button
            onClick={() => setActiveTab('pat')}
            className={`px-3 py-1.5 text-xs font-medium rounded-md transition-all ${
              activeTab === 'pat'
                ? 'bg-indigo-600 text-white shadow-sm'
                : 'text-slate-400 hover:text-slate-200'
            }`}
          >
            Personal Access Token
          </button>
        </div>
      </div>

      <div className="p-6 space-y-6">
        {activeTab === 'oauth' ? (
          <div>
            {!clientIdConfigured && (
              <div className="mb-6 p-4 bg-amber-950/40 border border-amber-500/30 rounded-xl text-amber-200 flex items-start gap-3">
                <AlertCircle className="w-5 h-5 text-amber-400 shrink-0 mt-0.5" />
                <div className="text-sm">
                  <p className="font-semibold text-amber-300 mb-1">OAuth Environment Variables Required</p>
                  <p className="text-amber-200/80">
                    To enable 1-click OAuth login, configure <code className="bg-amber-900/60 px-1.5 py-0.5 rounded text-amber-100 font-mono text-xs">GITHUB_CLIENT_ID</code> and <code className="bg-amber-900/60 px-1.5 py-0.5 rounded text-amber-100 font-mono text-xs">GITHUB_CLIENT_SECRET</code> in the AI Studio secrets/environment variables.
                  </p>
                </div>
              </div>
            )}

            <div className="space-y-4 text-slate-300 text-sm">
              <div className="flex items-start gap-3 bg-slate-950 p-4 rounded-xl border border-slate-800">
                <span className="flex items-center justify-center w-6 h-6 rounded-full bg-indigo-500/20 text-indigo-400 font-bold text-xs shrink-0 mt-0.5">
                  1
                </span>
                <div className="flex-1">
                  <p className="font-semibold text-slate-100 mb-1">Create a GitHub OAuth App</p>
                  <p className="text-slate-400 mb-2">
                    Go to GitHub Developer Settings and click <strong>"New OAuth App"</strong>.
                  </p>
                  <a
                    href="https://github.com/settings/developers"
                    target="_blank"
                    rel="noreferrer"
                    className="inline-flex items-center gap-1.5 text-xs text-indigo-400 hover:text-indigo-300 font-medium underline"
                  >
                    Open GitHub Developer Settings <ExternalLink className="w-3 h-3" />
                  </a>
                </div>
              </div>

              <div className="flex items-start gap-3 bg-slate-950 p-4 rounded-xl border border-slate-800">
                <span className="flex items-center justify-center w-6 h-6 rounded-full bg-indigo-500/20 text-indigo-400 font-bold text-xs shrink-0 mt-0.5">
                  2
                </span>
                <div className="flex-1">
                  <p className="font-semibold text-slate-100 mb-1">Set Callback URL in GitHub Settings</p>
                  <p className="text-slate-400 text-xs mb-2">
                    Copy this callback URL into the <strong>Authorization callback URL</strong> field on GitHub:
                  </p>

                  <div className="flex items-center gap-2 bg-slate-900 p-2.5 rounded-lg border border-slate-800 font-mono text-xs text-indigo-300">
                    <span className="truncate flex-1">{callbackUrl}</span>
                    <button
                      onClick={handleCopy}
                      className="p-1.5 rounded-md bg-slate-800 hover:bg-slate-700 text-slate-300 transition-colors shrink-0 flex items-center gap-1 text-xs"
                      title="Copy callback URL"
                    >
                      {copied ? <Check className="w-3.5 h-3.5 text-emerald-400" /> : <Copy className="w-3.5 h-3.5" />}
                      <span>{copied ? 'Copied' : 'Copy'}</span>
                    </button>
                  </div>
                </div>
              </div>

              <div className="flex items-start gap-3 bg-slate-950 p-4 rounded-xl border border-slate-800">
                <span className="flex items-center justify-center w-6 h-6 rounded-full bg-indigo-500/20 text-indigo-400 font-bold text-xs shrink-0 mt-0.5">
                  3
                </span>
                <div className="flex-1">
                  <p className="font-semibold text-slate-100 mb-1">Add Credentials to AI Studio</p>
                  <p className="text-slate-400 text-xs">
                    Set <code className="text-slate-200 bg-slate-900 px-1 rounded">GITHUB_CLIENT_ID</code> and <code className="text-slate-200 bg-slate-900 px-1 rounded">GITHUB_CLIENT_SECRET</code> in the app environment settings.
                  </p>
                </div>
              </div>
            </div>

            <div className="mt-6 flex flex-col sm:flex-row items-center justify-between gap-4 pt-4 border-t border-slate-800">
              <div className="flex items-center gap-2 text-xs text-slate-400">
                <ShieldCheck className="w-4 h-4 text-emerald-400" />
                <span>Secure server-side token authorization with HTTP-only cookies.</span>
              </div>

              <button
                onClick={onOAuthConnect}
                disabled={!clientIdConfigured}
                className={`w-full sm:w-auto px-6 py-2.5 rounded-xl font-semibold text-sm transition-all flex items-center justify-center gap-2 shadow-lg ${
                  clientIdConfigured
                    ? 'bg-gradient-to-r from-indigo-500 to-purple-600 hover:from-indigo-600 hover:to-purple-700 text-white shadow-indigo-500/25 cursor-pointer'
                    : 'bg-slate-800 text-slate-500 cursor-not-allowed border border-slate-700'
                }`}
              >
                <span>Connect via OAuth</span>
                <ExternalLink className="w-4 h-4" />
              </button>
            </div>
          </div>
        ) : (
          <div>
            <div className="p-4 bg-slate-950 border border-slate-800 rounded-xl mb-6">
              <div className="flex items-center gap-2 text-slate-200 font-medium text-sm mb-2">
                <Key className="w-4 h-4 text-indigo-400" />
                <span>Use Personal Access Token (PAT)</span>
              </div>
              <p className="text-slate-400 text-xs leading-relaxed mb-3">
                If you prefer not to create an OAuth app right now, you can generate a Personal Access Token on GitHub with <code className="text-indigo-300">repo</code> and <code className="text-indigo-300">read:user</code> scopes.
              </p>
              <a
                href="https://github.com/settings/tokens/new?scopes=repo,read:user,user:email&description=AI%20Studio%20GitHub%20Connect"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1.5 text-xs text-indigo-400 hover:text-indigo-300 font-medium underline"
              >
                Generate Token on GitHub <ExternalLink className="w-3 h-3" />
              </a>
            </div>

            <form onSubmit={handlePatSubmit} className="space-y-4">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  GitHub Personal Access Token (classic or fine-grained)
                </label>
                <input
                  type="password"
                  value={tokenInput}
                  onChange={(e) => setTokenInput(e.target.value)}
                  placeholder="ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
                  className="w-full px-4 py-2.5 bg-slate-950 border border-slate-800 rounded-xl text-slate-100 placeholder-slate-600 focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 text-sm font-mono"
                  required
                />
              </div>

              {tokenError && (
                <div className="p-3 bg-red-950/50 border border-red-500/30 rounded-xl text-red-300 text-xs flex items-center gap-2">
                  <AlertCircle className="w-4 h-4 text-red-400 shrink-0" />
                  <span>{tokenError}</span>
                </div>
              )}

              <button
                type="submit"
                disabled={isSubmitting || !tokenInput.trim()}
                className="w-full sm:w-auto px-6 py-2.5 bg-indigo-600 hover:bg-indigo-500 disabled:bg-slate-800 text-white disabled:text-slate-500 font-semibold text-sm rounded-xl transition-all flex items-center justify-center gap-2 cursor-pointer shadow-lg shadow-indigo-600/20"
              >
                {isSubmitting ? 'Validating Token...' : 'Authenticate Token'}
              </button>
            </form>
          </div>
        )}
      </div>
    </div>
  );
};
