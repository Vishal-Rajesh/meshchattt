import React, { useEffect, useState } from 'react';
import { Copy, Check, Download, FileCode, Smartphone, RefreshCw, AlertCircle } from 'lucide-react';
import { FlutterSourceFile } from '../types';

export const FlutterProjectExplorer: React.FC = () => {
  const [files, setFiles] = useState<FlutterSourceFile[]>([]);
  const [selectedPath, setSelectedPath] = useState<string>('lib/main.dart');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);

  const loadFiles = async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await fetch('/api/flutter/files');
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.error || 'Failed to load Flutter source files');
      }
      const data = await res.json();
      const loaded: FlutterSourceFile[] = Array.isArray(data.files) ? data.files : [];
      setFiles(loaded);
      if (loaded.length > 0 && !loaded.some((f) => f.path === selectedPath)) {
        setSelectedPath(loaded[0].path);
      }
    } catch (err: any) {
      setError(err?.message || 'Unable to load Flutter project files');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadFiles();
  }, []);

  const activeFile = files.find((f) => f.path === selectedPath) || files[0] || null;
  const wsOrigin = `${window.location.protocol === 'https:' ? 'wss:' : 'ws:'}//${window.location.host}/ws`;
  const runCmd = `cd flutter_app && flutter pub get && flutter run --dart-define=RELAY_URL=${wsOrigin}`;

  const handleCopy = (text: string) => {
    navigator.clipboard.writeText(text);
    setCopied(true);
    setTimeout(() => setCopied(false), 1800);
  };

  const handleDownloadFile = (file: FlutterSourceFile) => {
    const blob = new Blob([file.content], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = file.path.split('/').pop() || 'file.dart';
    a.click();
    URL.revokeObjectURL(url);
  };

  return (
    <div className="space-y-6">
      <div className="pb-6 border-b border-slate-800/80 flex flex-col lg:flex-row lg:items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl sm:text-3xl font-bold text-slate-100 tracking-tight">
            Flutter Mobile App Project
          </h1>
          <p className="text-sm text-slate-400 mt-1.5 max-w-2xl">
            Complete Material 3 Dart/Flutter client in <span className="font-mono text-slate-200">/flutter_app</span> implementing BLE LoRa radio scanning, WebSocket relay sync with this live server, 237-byte packet framing, and SHA-256 chunked file sharing.
          </p>
        </div>

        <button
          type="button"
          onClick={loadFiles}
          className="min-h-[44px] px-4 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-semibold text-slate-200 inline-flex items-center gap-2 cursor-pointer self-start"
        >
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
          <span>Refresh Files</span>
        </button>
      </div>

      {/* Run Command Box */}
      <div className="bg-[#111827] border border-slate-800 rounded-2xl p-5 space-y-3">
        <div className="flex items-center gap-2 text-sm font-semibold text-slate-200">
          <Smartphone className="w-4 h-4 text-emerald-400" />
          <span>Connect Your Flutter Mobile Build Directly to This Live Relay</span>
        </div>
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 bg-[#090D16] border border-slate-800 rounded-xl p-3 font-mono text-xs text-emerald-300">
          <span className="truncate">{runCmd}</span>
          <button
            type="button"
            onClick={() => handleCopy(runCmd)}
            className="min-h-[36px] px-3 bg-slate-900 hover:bg-slate-800 border border-slate-700 rounded-lg text-slate-200 font-sans font-semibold inline-flex items-center gap-1.5 shrink-0 cursor-pointer"
          >
            {copied ? <Check className="w-3.5 h-3.5 text-emerald-400" /> : <Copy className="w-3.5 h-3.5" />}
            <span>{copied ? 'Copied' : 'Copy Command'}</span>
          </button>
        </div>
      </div>

      {error && (
        <div className="p-4 bg-red-950/40 border border-red-500/30 rounded-xl text-red-200 text-xs flex items-center gap-2">
          <AlertCircle className="w-4 h-4 text-red-400 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {/* Source Explorer Split */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        <aside className="lg:col-span-4 bg-[#111827] border border-slate-800 rounded-2xl p-4 space-y-2 max-h-[560px] overflow-y-auto">
          <p className="text-xs font-semibold text-slate-400 px-2 pb-1">
            Project Files ({files.length})
          </p>
          {files.map((f) => {
            const active = activeFile?.path === f.path;
            return (
              <button
                key={f.path}
                type="button"
                onClick={() => setSelectedPath(f.path)}
                className={`w-full min-h-[42px] px-3 py-2 rounded-xl text-left text-xs font-mono flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                  active
                    ? 'bg-emerald-600/15 text-emerald-300 border border-emerald-500/30'
                    : 'text-slate-300 hover:bg-slate-900 border border-transparent'
                }`}
              >
                <span className="flex items-center gap-2 min-w-0">
                  <FileCode className="w-3.5 h-3.5 shrink-0 text-slate-400" />
                  <span className="truncate">{f.path}</span>
                </span>
                <span className="text-[11px] text-slate-500 shrink-0">
                  {(f.size / 1024).toFixed(1)} KB
                </span>
              </button>
            );
          })}
        </aside>

        <section className="lg:col-span-8 bg-[#111827] border border-slate-800 rounded-2xl overflow-hidden flex flex-col">
          {activeFile ? (
            <>
              <div className="px-4 py-3 border-b border-slate-800 flex items-center justify-between gap-3 bg-[#090D16]/60">
                <span className="text-xs font-mono font-semibold text-slate-200 truncate">
                  flutter_app/{activeFile.path}
                </span>
                <div className="flex items-center gap-2 shrink-0">
                  <button
                    type="button"
                    onClick={() => handleCopy(activeFile.content)}
                    className="min-h-[36px] px-3 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-xs font-medium text-slate-200 inline-flex items-center gap-1.5 cursor-pointer"
                  >
                    <Copy className="w-3.5 h-3.5" />
                    <span>Copy</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => handleDownloadFile(activeFile)}
                    className="min-h-[36px] px-3 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-xs font-medium text-slate-200 inline-flex items-center gap-1.5 cursor-pointer"
                  >
                    <Download className="w-3.5 h-3.5" />
                    <span>Download</span>
                  </button>
                </div>
              </div>
              <pre className="p-4 text-xs font-mono text-slate-200 overflow-auto max-h-[500px] leading-relaxed bg-[#090D16]">
                <code>{activeFile.content}</code>
              </pre>
            </>
          ) : (
            <div className="p-12 text-center text-sm text-slate-400">
              {loading ? 'Loading Flutter project files...' : 'No Flutter files found.'}
            </div>
          )}
        </section>
      </div>
    </div>
  );
};
