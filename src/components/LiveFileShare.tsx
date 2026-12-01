import React, { useRef, useState } from 'react';
import { Upload, Download, CheckCircle2, AlertCircle, FileText } from 'lucide-react';
import { LiveSharedFile } from '../types';

interface LiveFileShareProps {
  wsConnected: boolean;
  files: LiveSharedFile[];
  fileError: string | null;
  onClearError: () => void;
  onSendFile: (file: File, mode: 'hybrid' | 'pure-lora') => Promise<boolean>;
}

export const LiveFileShare: React.FC<LiveFileShareProps> = ({
  wsConnected,
  files,
  fileError,
  onClearError,
  onSendFile,
}) => {
  const [mode, setMode] = useState<'hybrid' | 'pure-lora'>('hybrid');
  const [sending, setSending] = useState(false);
  const inputRef = useRef<HTMLInputElement | null>(null);

  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setSending(true);
    await onSendFile(file, mode);
    setSending(false);
    if (inputRef.current) inputRef.current.value = '';
  };

  const sendSampleFile = async (type: 'gpx' | 'csv') => {
    setSending(true);
    if (type === 'gpx') {
      const gpx = `<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="MeshChat">
  <wpt lat="12.9716" lon="77.5946"><name>Base Camp Alpha</name></wpt>
  <wpt lat="12.9820" lon="77.6080"><name>Relay Hilltop</name></wpt>
</gpx>`;
      const file = new File([gpx], 'emergency_waypoints.gpx', { type: 'application/gpx+xml' });
      await onSendFile(file, mode);
    } else {
      const csv = [
        'timestamp,node_id,temp_c,battery_pct,snr_db',
        '2026-12-01T08:00:00Z,NODE-A1,24.6,94,11.2',
        '2026-12-01T08:05:00Z,NODE-B2,23.9,88,8.7',
        '2026-12-01T08:10:00Z,NODE-C3,22.4,99,12.1',
      ].join('\n');
      const file = new File([csv], 'sensor_telemetry.csv', { type: 'text/csv' });
      await onSendFile(file, mode);
    }
    setSending(false);
  };

  return (
    <div className="space-y-6">
      <div className="pb-6 border-b border-slate-800/80 flex flex-col lg:flex-row lg:items-end justify-between gap-4">
        <div>
          <h1 className="text-2xl sm:text-3xl font-bold text-slate-100 tracking-tight">
            Zero-Cost Hybrid File Sharing
          </h1>
          <p className="text-sm text-slate-400 mt-1.5 max-w-2xl">
            Transmit real files across connected sessions with SHA-256 verification. Pure LoRa enforces the 25 KB 1% ISM duty-cycle guard, while Hybrid Dual-Band negotiates over LoRa and streams chunks over the high-speed data plane.
          </p>
        </div>

        <div className="text-left lg:text-right font-mono">
          <p className="text-xs text-slate-400">Infrastructure Cost</p>
          <p className="text-2xl font-bold text-emerald-400">$0.00 / mo</p>
        </div>
      </div>

      {/* Upload & Strategy Controls */}
      <div className="bg-[#111827] border border-slate-800 rounded-2xl p-6 space-y-5">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
          <div className="flex items-center gap-1 p-1 bg-[#090D16] border border-slate-800 rounded-xl self-start">
            <button
              type="button"
              onClick={() => {
                onClearError();
                setMode('hybrid');
              }}
              className={`min-h-[40px] px-4 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                mode === 'hybrid' ? 'bg-emerald-600 text-white' : 'text-slate-400 hover:text-slate-100'
              }`}
            >
              Hybrid Dual-Band (Up to 10 MB)
            </button>
            <button
              type="button"
              onClick={() => {
                onClearError();
                setMode('pure-lora');
              }}
              className={`min-h-[40px] px-4 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                mode === 'pure-lora' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-slate-100'
              }`}
            >
              Pure Sub-GHz LoRa (&le; 25 KB)
            </button>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              disabled={sending || !wsConnected}
              onClick={() => sendSampleFile('gpx')}
              className="min-h-[44px] px-4 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-medium text-slate-200 cursor-pointer disabled:opacity-50"
            >
              Send Sample .GPX (240 B)
            </button>
            <button
              type="button"
              disabled={sending || !wsConnected}
              onClick={() => sendSampleFile('csv')}
              className="min-h-[44px] px-4 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-medium text-slate-200 cursor-pointer disabled:opacity-50"
            >
              Send Sample .CSV (180 B)
            </button>
          </div>
        </div>

        <div className="border border-dashed border-slate-700 rounded-2xl p-8 bg-[#090D16]/70 flex flex-col items-center justify-center text-center gap-3">
          <Upload className="w-7 h-7 text-emerald-400" />
          <div>
            <p className="text-sm font-semibold text-slate-100">
              Select a real file from your device to broadcast
            </p>
            <p className="text-xs text-slate-400 mt-1">
              Computed SHA-256 checksum verified automatically on receiving peers
            </p>
          </div>

          <input
            ref={inputRef}
            type="file"
            onChange={handleFileChange}
            className="hidden"
            id="mesh-file-input"
          />
          <label
            htmlFor="mesh-file-input"
            className={`min-h-[44px] px-5 py-2.5 rounded-xl font-semibold text-xs inline-flex items-center gap-2 cursor-pointer transition-colors ${
              sending || !wsConnected
                ? 'bg-slate-800 text-slate-500 pointer-events-none'
                : 'bg-emerald-600 hover:bg-emerald-500 text-white'
            }`}
          >
            <span>{sending ? 'Transmitting Chunks...' : 'Choose & Transmit File'}</span>
          </label>
        </div>

        {fileError && (
          <div className="p-4 bg-red-950/40 border border-red-500/30 rounded-xl text-red-200 text-xs flex items-center justify-between gap-3">
            <div className="flex items-center gap-2">
              <AlertCircle className="w-4 h-4 text-red-400 shrink-0" />
              <span>{fileError}</span>
            </div>
            <button
              type="button"
              onClick={onClearError}
              className="text-red-300 hover:text-white font-semibold cursor-pointer"
            >
              Dismiss
            </button>
          </div>
        )}
      </div>

      {/* Transfer List */}
      <div className="bg-[#111827] border border-slate-800 rounded-2xl p-6 space-y-4">
        <div className="flex items-center justify-between">
          <h2 className="text-base font-bold text-slate-100">Transferred &amp; Received Files</h2>
          <span className="text-xs text-slate-400 font-mono">{files.length} files</span>
        </div>

        {files.length === 0 ? (
          <p className="text-sm text-slate-400 py-8 text-center">
            No files transmitted yet. Choose a file or send a sample GPX/CSV payload above.
          </p>
        ) : (
          <div className="space-y-3">
            {files.map((item) => {
              const pct = Math.round((item.receivedChunks / Math.max(1, item.totalChunks)) * 100);
              const sizeLabel =
                item.sizeBytes >= 1024 * 1024
                  ? `${(item.sizeBytes / (1024 * 1024)).toFixed(2)} MB`
                  : `${Math.max(0.1, item.sizeBytes / 1024).toFixed(1)} KB`;
              const isReady = item.receivedChunks >= item.totalChunks;

              return (
                <div
                  key={item.id}
                  className="p-4 bg-[#090D16] border border-slate-800 rounded-xl space-y-3"
                >
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                    <div className="flex items-center gap-3 min-w-0">
                      <FileText className="w-5 h-5 text-indigo-400 shrink-0" />
                      <div className="min-w-0">
                        <p className="text-sm font-semibold text-slate-100 truncate">{item.fileName}</p>
                        <p className="text-xs text-slate-400 font-mono truncate">
                          {sizeLabel} · {item.mode === 'hybrid' ? 'Hybrid Dual-Band' : 'Pure LoRa'} · From {item.senderCallsign} · SHA-256 {item.sha256.slice(0, 12)}...
                        </p>
                      </div>
                    </div>

                    <div className="flex items-center gap-3 shrink-0">
                      {isReady ? (
                        <span className="inline-flex items-center gap-1.5 text-xs font-medium text-emerald-400">
                          <CheckCircle2 className="w-4 h-4" />
                          <span>Verified</span>
                        </span>
                      ) : (
                        <span className="text-xs font-mono text-slate-300">
                          {item.receivedChunks}/{item.totalChunks} chunks ({pct}%)
                        </span>
                      )}

                      {isReady && (
                        <a
                          href={item.blobUrl || `/api/mesh/files/${encodeURIComponent(item.id)}`}
                          download={item.fileName}
                          className="min-h-[40px] px-3.5 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-700 text-xs font-semibold text-slate-100 inline-flex items-center gap-1.5"
                        >
                          <Download className="w-3.5 h-3.5" />
                          <span>Download</span>
                        </a>
                      )}
                    </div>
                  </div>

                  <div className="w-full h-2 bg-slate-900 rounded-full overflow-hidden border border-slate-800">
                    <div
                      className="h-full bg-emerald-500 transition-all duration-150"
                      style={{ width: `${pct}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
};
