import React, { useMemo, useState } from 'react';
import { Send, Wifi, WifiOff, Radio, Check, Clock, Edit3 } from 'lucide-react';
import { LiveMeshMessage, MeshPeer } from '../types';

interface LiveMessengerProps {
  wsConnected: boolean;
  selfId: string;
  callsign: string;
  isOffline: boolean;
  peers: MeshPeer[];
  messages: LiveMeshMessage[];
  logs: string[];
  onUpdateCallsign: (name: string) => void;
  onToggleOffline: () => void;
  onSendMessage: (opts: {
    body: string;
    channel: string;
    targetId?: string | null;
    hopLimit: number;
    wantAck: boolean;
  }) => void;
}

const CHANNELS = ['#LongFast', '#Emergency', '#FieldOps'];

export const LiveMessenger: React.FC<LiveMessengerProps> = ({
  wsConnected,
  selfId,
  callsign,
  isOffline,
  peers,
  messages,
  logs,
  onUpdateCallsign,
  onToggleOffline,
  onSendMessage,
}) => {
  const [selectedChannel, setSelectedChannel] = useState('#LongFast');
  const [directTargetId, setDirectTargetId] = useState<string | null>(null);
  const [draft, setDraft] = useState('');
  const [hopLimit, setHopLimit] = useState(3);
  const [wantAck, setWantAck] = useState(true);
  const [editingCallsign, setEditingCallsign] = useState(false);
  const [callsignInput, setCallsignInput] = useState(callsign);

  const visibleMessages = useMemo(() => {
    return messages.filter((m) => {
      if (directTargetId) {
        return (
          (m.senderId === selfId && m.targetId === directTargetId) ||
          (m.senderId === directTargetId && m.targetId === selfId)
        );
      }
      return !m.targetId && m.channel === selectedChannel;
    });
  }, [messages, directTargetId, selfId, selectedChannel]);

  const activeTargetPeer = useMemo(
    () => peers.find((p) => p.id === directTargetId) || null,
    [peers, directTargetId]
  );

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!draft.trim()) return;
    onSendMessage({
      body: draft,
      channel: selectedChannel,
      targetId: directTargetId,
      hopLimit,
      wantAck,
    });
    setDraft('');
  };

  const handleSaveCallsign = (e: React.FormEvent) => {
    e.preventDefault();
    if (callsignInput.trim()) {
      onUpdateCallsign(callsignInput);
    }
    setEditingCallsign(false);
  };

  return (
    <div className="space-y-6">
      {/* Page Header */}
      <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 pb-6 border-b border-slate-800/80">
        <div>
          <h1 className="text-2xl sm:text-3xl font-bold text-slate-100 tracking-tight">
            MeshChat Off-Grid Messenger
          </h1>
          <div className="flex flex-wrap items-center gap-2 text-xs text-slate-400 mt-1.5">
            <span className="inline-flex items-center gap-1.5">
              <span
                className={`w-2 h-2 rounded-full ${
                  wsConnected ? 'bg-emerald-400 animate-pulse' : 'bg-amber-400'
                }`}
              />
              {wsConnected ? 'Live Relay Connected' : 'Reconnecting'}
            </span>
            <span aria-hidden="true">·</span>
            <span className="font-mono">{selfId || 'Assigning ID'}</span>
            <span aria-hidden="true">·</span>
            <span>Open a second tab or phone on this URL to message in real time</span>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-3">
          {editingCallsign ? (
            <form onSubmit={handleSaveCallsign} className="flex items-center gap-2">
              <input
                type="text"
                value={callsignInput}
                onChange={(e) => setCallsignInput(e.target.value)}
                maxLength={24}
                className="min-h-[44px] px-3 bg-slate-900 border border-slate-700 rounded-xl text-xs text-slate-100 focus:outline-none focus:border-emerald-500"
              />
              <button
                type="submit"
                className="min-h-[44px] px-4 bg-emerald-600 hover:bg-emerald-500 text-white rounded-xl text-xs font-semibold cursor-pointer"
              >
                Save
              </button>
            </form>
          ) : (
            <button
              type="button"
              onClick={() => {
                setCallsignInput(callsign);
                setEditingCallsign(true);
              }}
              className="min-h-[44px] px-4 bg-slate-900 hover:bg-slate-800 border border-slate-800 rounded-xl text-xs font-medium text-slate-200 flex items-center gap-2 cursor-pointer"
            >
              <Edit3 className="w-3.5 h-3.5 text-slate-400" />
              <span>Callsign: {callsign}</span>
            </button>
          )}

          <button
            type="button"
            onClick={onToggleOffline}
            className={`min-h-[44px] px-4 rounded-xl text-xs font-semibold border flex items-center gap-2 cursor-pointer transition-colors ${
              isOffline
                ? 'bg-amber-950/40 border-amber-500/40 text-amber-300'
                : 'bg-slate-900 hover:bg-slate-800 border-slate-800 text-slate-200'
            }`}
          >
            {isOffline ? <WifiOff className="w-4 h-4" /> : <Wifi className="w-4 h-4 text-emerald-400" />}
            <span>{isOffline ? 'Node Offline (Queueing)' : 'Node Online'}</span>
          </button>
        </div>
      </div>

      {/* Main Workspace Split */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">
        {/* Left Sidebar: Channels & Discovered Peers */}
        <aside className="lg:col-span-4 bg-[#111827] border border-slate-800 rounded-2xl p-5 flex flex-col justify-between gap-6">
          <div className="space-y-6">
            <div>
              <h2 className="text-sm font-semibold text-slate-200 mb-3">Broadcast Channels</h2>
              <div className="space-y-1.5">
                {CHANNELS.map((ch) => {
                  const active = !directTargetId && selectedChannel === ch;
                  return (
                    <button
                      key={ch}
                      type="button"
                      onClick={() => {
                        setDirectTargetId(null);
                        setSelectedChannel(ch);
                      }}
                      className={`w-full min-h-[44px] px-3.5 rounded-xl text-left text-sm font-medium flex items-center justify-between transition-colors cursor-pointer ${
                        active
                          ? 'bg-emerald-600/15 text-emerald-300 border border-emerald-500/30'
                          : 'text-slate-300 hover:bg-slate-900 border border-transparent'
                      }`}
                    >
                      <span>{ch}</span>
                      <span className="text-xs text-slate-500 font-mono">PSK</span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="pt-4 border-t border-slate-800/80">
              <div className="flex items-center justify-between mb-3">
                <h2 className="text-sm font-semibold text-slate-200">Mesh Peers</h2>
                <span className="text-xs text-slate-400 font-mono">{peers.length} nodes</span>
              </div>

              <div className="space-y-2 max-h-64 overflow-y-auto pr-1">
                {peers.map((peer) => {
                  const isSelf = peer.id === selfId;
                  const selected = directTargetId === peer.id;
                  return (
                    <button
                      key={peer.id}
                      type="button"
                      disabled={isSelf}
                      onClick={() => setDirectTargetId(peer.id)}
                      className={`w-full min-h-[48px] px-3.5 py-2.5 rounded-xl text-left flex items-center justify-between gap-3 transition-colors border ${
                        isSelf
                          ? 'bg-slate-900/40 border-slate-800/60 text-slate-400 cursor-default'
                          : selected
                          ? 'bg-indigo-600/15 border-indigo-500/40 text-slate-100 cursor-pointer'
                          : 'bg-slate-950/40 hover:bg-slate-900 border-slate-800/60 text-slate-200 cursor-pointer'
                      }`}
                    >
                      <div className="min-w-0">
                        <p className="text-sm font-medium truncate">
                          {peer.callsign} {isSelf ? '(You)' : ''}
                        </p>
                        <p className="text-xs text-slate-400 font-mono">
                          {peer.role} · SNR {peer.snr.toFixed(1)} dB · {peer.battery}%
                        </p>
                      </div>
                      <span
                        className={`text-xs font-medium shrink-0 ${
                          peer.online ? 'text-emerald-400' : 'text-amber-400'
                        }`}
                      >
                        {peer.online ? 'Online' : 'Offline'}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>
          </div>

          {/* Compact Radio Log */}
          <div className="pt-4 border-t border-slate-800/80">
            <h3 className="text-xs font-semibold text-slate-400 mb-2">Packet Telemetry</h3>
            <div className="bg-[#090D16] border border-slate-800 rounded-xl p-3 font-mono text-[11px] text-slate-400 space-y-1 max-h-28 overflow-y-auto">
              {logs.length === 0 ? (
                <p>Listening for LoRa / WebSocket frames...</p>
              ) : (
                logs.slice(0, 6).map((line, i) => (
                  <p key={i} className="truncate">
                    {line}
                  </p>
                ))
              )}
            </div>
          </div>
        </aside>

        {/* Right Main Chat Pane */}
        <section className="lg:col-span-8 bg-[#111827] border border-slate-800 rounded-2xl flex flex-col min-h-[540px]">
          {/* Chat Header */}
          <div className="px-5 py-4 border-b border-slate-800 flex items-center justify-between gap-4">
            <div className="flex items-center gap-3 min-w-0">
              <Radio className="w-5 h-5 text-emerald-400 shrink-0" />
              <div className="min-w-0">
                <h2 className="text-base font-bold text-slate-100 truncate">
                  {activeTargetPeer ? `Direct Message: ${activeTargetPeer.callsign}` : selectedChannel}
                </h2>
                <p className="text-xs text-slate-400">
                  {activeTargetPeer
                    ? activeTargetPeer.online
                      ? 'Direct AES-256-CTR route active'
                      : 'Peer offline — messages queue via Store-and-Forward'
                    : 'Managed flooding broadcast across active relays'}
                </p>
              </div>
            </div>

            {activeTargetPeer && (
              <button
                type="button"
                onClick={() => setDirectTargetId(null)}
                className="min-h-[40px] px-3 text-xs font-medium text-slate-300 hover:text-white bg-slate-900 border border-slate-800 rounded-xl cursor-pointer shrink-0"
              >
                Back to Channel
              </button>
            )}
          </div>

          {/* Messages Stream */}
          <div className="flex-1 p-5 space-y-4 overflow-y-auto max-h-[420px]">
            {visibleMessages.length === 0 ? (
              <div className="h-full flex flex-col items-center justify-center text-center py-16 text-slate-400">
                <p className="text-sm font-medium text-slate-300">No packets on this channel yet</p>
                <p className="text-xs text-slate-500 mt-1">
                  Send a message below to broadcast through the live relay to all connected tabs and Flutter devices.
                </p>
              </div>
            ) : (
              visibleMessages.map((msg) => {
                const isMine = msg.senderId === selfId;
                const timeStr = new Date(msg.timestamp).toLocaleTimeString([], {
                  hour: '2-digit',
                  minute: '2-digit',
                  second: '2-digit',
                });
                return (
                  <div key={msg.id} className={`flex flex-col ${isMine ? 'items-end' : 'items-start'}`}>
                    <div
                      className={`max-w-[85%] sm:max-w-lg px-4 py-3 rounded-2xl border ${
                        isMine
                          ? 'bg-emerald-950/60 border-emerald-500/30 text-slate-100'
                          : 'bg-[#090D16] border-slate-800 text-slate-100'
                      }`}
                    >
                      <div className="flex items-center gap-2 text-xs text-slate-400 mb-1 font-mono">
                        <span className="font-sans font-semibold text-slate-200">{msg.senderCallsign}</span>
                        <span aria-hidden="true">·</span>
                        <span>{msg.packetId}</span>
                        <span aria-hidden="true">·</span>
                        <span>TTL {msg.hopLimit}</span>
                      </div>
                      <p className="text-sm leading-relaxed text-slate-100 break-words">{msg.body}</p>
                      <div className="flex items-center justify-end gap-2 text-[11px] text-slate-400 mt-2 font-mono">
                        <span>{timeStr}</span>
                        <span aria-hidden="true">·</span>
                        {msg.ackStatus === 'queued' ? (
                          <span className="inline-flex items-center gap-1 text-amber-400">
                            <Clock className="w-3 h-3" />
                            Queued (Store &amp; Forward)
                          </span>
                        ) : (
                          <span className="inline-flex items-center gap-1 text-emerald-400">
                            <Check className="w-3 h-3" />
                            {msg.ackStatus === 'acked' ? 'ACKed' : 'Relayed'}
                          </span>
                        )}
                      </div>
                    </div>
                  </div>
                );
              })
            )}
          </div>

          {/* Composer */}
          <form onSubmit={handleSubmit} className="p-4 border-t border-slate-800 bg-[#090D16]/60 rounded-b-2xl space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-4 text-xs text-slate-400">
              <div className="flex items-center gap-3">
                <label htmlFor="hop-limit" className="font-mono whitespace-nowrap">
                  Hop Limit: {hopLimit}
                </label>
                <input
                  id="hop-limit"
                  type="range"
                  min={1}
                  max={7}
                  value={hopLimit}
                  onChange={(e) => setHopLimit(Number(e.target.value))}
                  className="w-28 accent-emerald-500 cursor-pointer"
                />
              </div>

              <label className="inline-flex items-center gap-2 cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={wantAck}
                  onChange={(e) => setWantAck(e.target.checked)}
                  className="accent-emerald-500 w-4 h-4 cursor-pointer"
                />
                <span>Request Delivery ACK</span>
              </label>
            </div>

            <div className="flex items-center gap-3">
              <input
                type="text"
                value={draft}
                onChange={(e) => setDraft(e.target.value)}
                maxLength={220}
                placeholder={
                  activeTargetPeer
                    ? `Send encrypted DM to ${activeTargetPeer.callsign}...`
                    : `Broadcast message to ${selectedChannel}...`
                }
                className="flex-1 min-h-[48px] px-4 bg-[#090D16] border border-slate-800 rounded-xl text-sm text-slate-100 placeholder-slate-500 focus:outline-none focus:border-emerald-500"
              />
              <button
                type="submit"
                disabled={!draft.trim() || !wsConnected}
                className="min-h-[48px] px-5 bg-emerald-600 hover:bg-emerald-500 disabled:bg-slate-800 disabled:text-slate-500 text-white font-semibold text-sm rounded-xl flex items-center gap-2 cursor-pointer transition-colors shrink-0"
              >
                <Send className="w-4 h-4" />
                <span>Send</span>
              </button>
            </div>
          </form>
        </section>
      </div>
    </div>
  );
};
