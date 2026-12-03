import React, { useMemo, useRef, useState } from 'react';
import {
  Send,
  Wifi,
  WifiOff,
  Check,
  CheckCheck,
  Clock,
  Edit3,
  Search,
  Hash,
  ArrowLeft,
  SlidersHorizontal,
  Paperclip,
  Lock,
} from 'lucide-react';
import { LiveMeshMessage, MeshPeer } from '../types';

interface LiveMessengerProps {
  wsConnected: boolean;
  selfId: string;
  callsign: string;
  isOffline: boolean;
  peers: MeshPeer[];
  messages: LiveMeshMessage[];
  unreadCounts: Record<string, number>;
  onMarkRead: (conversationKey: string) => void;
  onUpdateCallsign: (name: string) => void;
  onToggleOffline: () => void;
  onSendMessage: (opts: {
    body: string;
    channel: string;
    targetId?: string | null;
    hopLimit: number;
    wantAck: boolean;
  }) => void;
  onSendFile: (
    file: File,
    mode: 'hybrid' | 'pure-lora',
    recipient?: { targetId?: string | null; targetCallsign?: string | null }
  ) => Promise<boolean>;
}

const CHANNELS = [
  { id: '#LongFast', subtitle: 'Everyone nearby' },
  { id: '#Emergency', subtitle: 'Urgent alerts & SOS' },
  { id: '#FieldOps', subtitle: 'Team coordination' },
];

const AVATAR_BG = [
  'bg-emerald-600',
  'bg-indigo-600',
  'bg-sky-600',
  'bg-amber-600',
  'bg-rose-600',
  'bg-violet-600',
];

function getAvatarColor(name: string): string {
  let sum = 0;
  for (let i = 0; i < name.length; i++) sum += name.charCodeAt(i);
  return AVATAR_BG[sum % AVATAR_BG.length];
}

function getInitials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return 'P';
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

export const LiveMessenger: React.FC<LiveMessengerProps> = ({
  wsConnected,
  selfId,
  callsign,
  isOffline,
  peers,
  messages,
  unreadCounts,
  onMarkRead,
  onUpdateCallsign,
  onToggleOffline,
  onSendMessage,
  onSendFile,
}) => {
  const [selectedChannel, setSelectedChannel] = useState('#LongFast');
  const [directTargetId, setDirectTargetId] = useState<string | null>(null);
  const [mobileShowChat, setMobileShowChat] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [draft, setDraft] = useState('');
  const [hopLimit, setHopLimit] = useState(3);
  const [wantAck, setWantAck] = useState(true);
  const [showRoutingMenu, setShowRoutingMenu] = useState(false);
  const [editingCallsign, setEditingCallsign] = useState(false);
  const [callsignInput, setCallsignInput] = useState(callsign);
  const [sendingFileNotice, setSendingFileNotice] = useState<string | null>(null);

  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const otherPeers = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return peers
      .filter((p) => p.id !== selfId)
      .filter((p) => !q || p.callsign.toLowerCase().includes(q));
  }, [peers, selfId, searchQuery]);

  const filteredChannels = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return CHANNELS.filter((ch) => !q || ch.id.toLowerCase().includes(q));
  }, [searchQuery]);

  const activeTargetPeer = useMemo(
    () => peers.find((p) => p.id === directTargetId) || null,
    [peers, directTargetId]
  );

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

  const selectDirectPeer = (peerId: string) => {
    setDirectTargetId(peerId);
    setMobileShowChat(true);
    setShowRoutingMenu(false);
    onMarkRead(peerId);
  };

  const selectChannel = (channelId: string) => {
    setDirectTargetId(null);
    setSelectedChannel(channelId);
    setMobileShowChat(true);
    setShowRoutingMenu(false);
    onMarkRead(channelId);
  };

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

  const handleInlineFileUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const recipientName = activeTargetPeer ? activeTargetPeer.callsign : selectedChannel;
    setSendingFileNotice(`Sending ${file.name} to ${recipientName}...`);
    const ok = await onSendFile(
      file,
      'hybrid',
      activeTargetPeer
        ? { targetId: activeTargetPeer.id, targetCallsign: activeTargetPeer.callsign }
        : undefined
    );
    setSendingFileNotice(ok ? `Sent ${file.name} to ${recipientName}` : `Could not send ${file.name}`);
    setTimeout(() => setSendingFileNotice(null), 3500);
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  return (
    <div className="space-y-5">
      {/* Minimal Clean Top Context Bar */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-slate-100 tracking-tight">Messages</h1>
          <div className="flex items-center gap-2 text-xs text-slate-400 mt-1">
            <span className={`w-2 h-2 rounded-full ${wsConnected ? 'bg-emerald-400' : 'bg-amber-400'}`} />
            <span>{wsConnected ? 'Connected' : 'Connecting...'}</span>
            <span aria-hidden="true">·</span>
            <span>Private 1-to-1 chats and nearby channels</span>
          </div>
        </div>

        <button
          type="button"
          onClick={onToggleOffline}
          className={`min-h-[44px] px-4 rounded-xl text-xs font-semibold border inline-flex items-center gap-2 self-start sm:self-auto cursor-pointer transition-colors ${
            isOffline
              ? 'bg-amber-950/40 border-amber-500/40 text-amber-300'
              : 'bg-[#111827] hover:bg-slate-800 border-slate-800 text-slate-200'
          }`}
        >
          {isOffline ? <WifiOff className="w-4 h-4" /> : <Wifi className="w-4 h-4 text-emerald-400" />}
          <span>{isOffline ? 'Offline (Queueing)' : 'Online'}</span>
        </button>
      </div>

      {/* Main 2-Column Inbox + Chat Surface */}
      <div className="bg-[#0F172A] border border-slate-800 rounded-2xl overflow-hidden grid grid-cols-1 lg:grid-cols-12 min-h-[600px]">
        {/* Left Sidebar: Your Profile, Search, People (1-to-1), Channels */}
        <aside
          className={`lg:col-span-4 border-b lg:border-b-0 lg:border-r border-slate-800 flex flex-col ${
            mobileShowChat ? 'hidden lg:flex' : 'flex'
          }`}
        >
          {/* Your Name Strip */}
          <div className="p-4 border-b border-slate-800/80 bg-[#111827]/70">
            {editingCallsign ? (
              <form onSubmit={handleSaveCallsign} className="flex items-center gap-2">
                <input
                  type="text"
                  value={callsignInput}
                  onChange={(e) => setCallsignInput(e.target.value)}
                  maxLength={24}
                  autoFocus
                  placeholder="Enter your name"
                  className="flex-1 min-h-[40px] px-3 bg-[#090D16] border border-slate-700 rounded-xl text-sm text-slate-100 focus:outline-none focus:border-emerald-500"
                />
                <button
                  type="submit"
                  className="min-h-[40px] px-3.5 bg-emerald-600 hover:bg-emerald-500 text-white rounded-xl text-xs font-semibold cursor-pointer"
                >
                  Save
                </button>
              </form>
            ) : (
              <div className="flex items-center justify-between gap-3">
                <div className="flex items-center gap-3 min-w-0">
                  <div
                    className={`w-10 h-10 rounded-full ${getAvatarColor(
                      callsign
                    )} flex items-center justify-center text-white text-xs font-bold shrink-0`}
                  >
                    {getInitials(callsign)}
                  </div>
                  <div className="min-w-0">
                    <p className="text-sm font-semibold text-slate-100 truncate">{callsign}</p>
                    <p className="text-xs text-slate-400">Your visible name</p>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    setCallsignInput(callsign);
                    setEditingCallsign(true);
                  }}
                  title="Edit your name"
                  className="min-h-[40px] px-3 rounded-xl hover:bg-slate-800 text-xs font-medium text-slate-300 inline-flex items-center gap-1.5 cursor-pointer transition-colors shrink-0"
                >
                  <Edit3 className="w-3.5 h-3.5" />
                  <span>Rename</span>
                </button>
              </div>
            )}
          </div>

          {/* Search */}
          <div className="p-3 border-b border-slate-800/80">
            <div className="relative">
              <Search className="w-4 h-4 text-slate-500 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search people or channels..."
                className="w-full min-h-[40px] pl-10 pr-3 bg-[#090D16] border border-slate-800 rounded-xl text-sm text-slate-100 placeholder-slate-500 focus:outline-none focus:border-emerald-500"
              />
            </div>
          </div>

          {/* Conversations List */}
          <div className="flex-1 overflow-y-auto p-3 space-y-5">
            {/* People (1-to-1 Chat) */}
            <div>
              <div className="flex items-center justify-between px-2 mb-2">
                <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
                  People · 1-to-1 Chat
                </span>
                <span className="text-xs text-slate-500 font-mono">{otherPeers.length}</span>
              </div>

              {otherPeers.length === 0 ? (
                <p className="px-2 py-3 text-xs text-slate-500">
                  No matching people nearby. Open another tab or connect a phone to chat privately.
                </p>
              ) : (
                <div className="space-y-1">
                  {otherPeers.map((peer) => {
                    const selected = directTargetId === peer.id;
                    const dmList = messages.filter(
                      (m) =>
                        (m.senderId === selfId && m.targetId === peer.id) ||
                        (m.senderId === peer.id && m.targetId === selfId)
                    );
                    const lastMsg = dmList.length > 0 ? dmList[dmList.length - 1] : null;
                    const unread = unreadCounts[peer.id] || 0;

                    return (
                      <button
                        key={peer.id}
                        type="button"
                        onClick={() => selectDirectPeer(peer.id)}
                        className={`w-full min-h-[56px] px-3 py-2.5 rounded-xl text-left flex items-center gap-3 transition-colors cursor-pointer ${
                          selected
                            ? 'bg-emerald-600/15 border border-emerald-500/30'
                            : 'hover:bg-slate-800/60 border border-transparent'
                        }`}
                      >
                        <div className="relative shrink-0">
                          <div
                            className={`w-10 h-10 rounded-full ${getAvatarColor(
                              peer.callsign
                            )} flex items-center justify-center text-white text-xs font-bold`}
                          >
                            {getInitials(peer.callsign)}
                          </div>
                          <span
                            className={`w-3 h-3 rounded-full border-2 border-[#0F172A] absolute -bottom-0.5 -right-0.5 ${
                              peer.online ? 'bg-emerald-400' : 'bg-amber-400'
                            }`}
                          />
                        </div>

                        <div className="flex-1 min-w-0">
                          <div className="flex items-center justify-between gap-2">
                            <p className="text-sm font-semibold text-slate-100 truncate">{peer.callsign}</p>
                            {lastMsg && (
                              <span className="text-[11px] text-slate-500 font-mono shrink-0">
                                {new Date(lastMsg.timestamp).toLocaleTimeString([], {
                                  hour: 'numeric',
                                  minute: '2-digit',
                                })}
                              </span>
                            )}
                          </div>
                          <div className="flex items-center justify-between gap-2 mt-0.5">
                            <p className="text-xs text-slate-400 truncate">
                              {lastMsg
                                ? lastMsg.senderId === selfId
                                  ? `You: ${lastMsg.body}`
                                  : lastMsg.body
                                : peer.online
                                ? 'Tap to start private chat'
                                : 'Offline · Messages queue'}
                            </p>
                            {unread > 0 && (
                              <span className="min-w-[18px] h-[18px] px-1 rounded-full bg-emerald-500 text-[#041F15] text-[11px] font-bold flex items-center justify-center shrink-0">
                                {unread}
                              </span>
                            )}
                          </div>
                        </div>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>

            {/* Group Channels */}
            <div>
              <div className="px-2 mb-2">
                <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
                  Channels
                </span>
              </div>

              <div className="space-y-1">
                {filteredChannels.map((ch) => {
                  const selected = !directTargetId && selectedChannel === ch.id;
                  const chMsgs = messages.filter((m) => !m.targetId && m.channel === ch.id);
                  const lastMsg = chMsgs.length > 0 ? chMsgs[chMsgs.length - 1] : null;
                  const unread = unreadCounts[ch.id] || 0;

                  return (
                    <button
                      key={ch.id}
                      type="button"
                      onClick={() => selectChannel(ch.id)}
                      className={`w-full min-h-[52px] px-3 py-2 rounded-xl text-left flex items-center gap-3 transition-colors cursor-pointer ${
                        selected
                          ? 'bg-emerald-600/15 border border-emerald-500/30'
                          : 'hover:bg-slate-800/60 border border-transparent'
                      }`}
                    >
                      <div className="w-10 h-10 rounded-xl bg-slate-800/90 flex items-center justify-center text-emerald-400 shrink-0">
                        <Hash className="w-4 h-4" />
                      </div>
                      <div className="flex-1 min-w-0">
                        <div className="flex items-center justify-between gap-2">
                          <p className="text-sm font-semibold text-slate-100 truncate">{ch.id}</p>
                          {unread > 0 && (
                            <span className="min-w-[18px] h-[18px] px-1 rounded-full bg-emerald-500 text-[#041F15] text-[11px] font-bold flex items-center justify-center shrink-0">
                              {unread}
                            </span>
                          )}
                        </div>
                        <p className="text-xs text-slate-400 truncate mt-0.5">
                          {lastMsg ? `${lastMsg.senderCallsign}: ${lastMsg.body}` : ch.subtitle}
                        </p>
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </aside>

        {/* Right Conversation Pane */}
        <section
          className={`lg:col-span-8 flex flex-col bg-[#0B1120] ${
            mobileShowChat ? 'flex' : 'hidden lg:flex'
          }`}
        >
          {/* Conversation Top Bar */}
          <div className="px-5 py-3.5 border-b border-slate-800 bg-[#111827]/70 flex items-center justify-between gap-4 relative">
            <div className="flex items-center gap-3 min-w-0">
              <button
                type="button"
                onClick={() => setMobileShowChat(false)}
                className="lg:hidden min-w-[40px] min-h-[40px] rounded-xl hover:bg-slate-800 flex items-center justify-center text-slate-300 cursor-pointer"
                aria-label="Back to people list"
              >
                <ArrowLeft className="w-5 h-5" />
              </button>

              {activeTargetPeer ? (
                <div
                  className={`w-10 h-10 rounded-full ${getAvatarColor(
                    activeTargetPeer.callsign
                  )} flex items-center justify-center text-white text-xs font-bold shrink-0`}
                >
                  {getInitials(activeTargetPeer.callsign)}
                </div>
              ) : (
                <div className="w-10 h-10 rounded-xl bg-slate-800 flex items-center justify-center text-emerald-400 shrink-0">
                  <Hash className="w-4 h-4" />
                </div>
              )}

              <div className="min-w-0">
                <h2 className="text-base font-bold text-slate-100 truncate">
                  {activeTargetPeer ? activeTargetPeer.callsign : selectedChannel}
                </h2>
                <p className="text-xs text-slate-400 truncate">
                  {activeTargetPeer
                    ? activeTargetPeer.online
                      ? 'Online · Private 1-to-1 chat'
                      : 'Offline · Messages deliver when back'
                    : 'Group broadcast channel'}
                </p>
              </div>
            </div>

            <button
              type="button"
              onClick={() => setShowRoutingMenu((v) => !v)}
              title="Delivery settings"
              className="min-h-[40px] px-3 rounded-xl hover:bg-slate-800 border border-slate-800 text-xs font-medium text-slate-300 inline-flex items-center gap-2 cursor-pointer shrink-0"
            >
              <SlidersHorizontal className="w-4 h-4" />
              <span className="hidden sm:inline">Delivery</span>
            </button>

            {showRoutingMenu && (
              <div className="absolute right-4 top-16 z-20 w-72 p-4 bg-[#121A2B] border border-slate-700 rounded-2xl shadow-xl space-y-4">
                <div className="flex items-center justify-between">
                  <span className="text-sm font-semibold text-slate-100">Delivery Preferences</span>
                  <button
                    type="button"
                    onClick={() => setShowRoutingMenu(false)}
                    className="text-xs text-slate-400 hover:text-white cursor-pointer"
                  >
                    Done
                  </button>
                </div>
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between text-xs text-slate-300">
                    <span>Relay Hop Limit</span>
                    <span className="font-mono text-emerald-400">{hopLimit} hops</span>
                  </div>
                  <input
                    type="range"
                    min={1}
                    max={7}
                    value={hopLimit}
                    onChange={(e) => setHopLimit(Number(e.target.value))}
                    className="w-full accent-emerald-500 cursor-pointer"
                  />
                </div>
                <label className="flex items-center justify-between text-xs text-slate-300 cursor-pointer">
                  <span>Request Delivery Receipt</span>
                  <input
                    type="checkbox"
                    checked={wantAck}
                    onChange={(e) => setWantAck(e.target.checked)}
                    className="accent-emerald-500 w-4 h-4 cursor-pointer"
                  />
                </label>
              </div>
            )}
          </div>

          {/* Messages Stream */}
          <div className="flex-1 p-5 space-y-3 overflow-y-auto max-h-[460px]">
            {visibleMessages.length === 0 ? (
              <div className="h-full flex flex-col items-center justify-center text-center py-16 text-slate-400">
                <div className="w-12 h-12 rounded-2xl bg-slate-900 border border-slate-800 flex items-center justify-center mb-3 text-slate-500">
                  {activeTargetPeer ? <Lock className="w-5 h-5" /> : <Hash className="w-5 h-5" />}
                </div>
                <p className="text-sm font-semibold text-slate-200">
                  {activeTargetPeer
                    ? `Private conversation with ${activeTargetPeer.callsign}`
                    : `No messages in ${selectedChannel} yet`}
                </p>
                <p className="text-xs text-slate-500 mt-1 max-w-sm">
                  {activeTargetPeer
                    ? `Only you and ${activeTargetPeer.callsign} receive messages and files sent in this chat.`
                    : 'Write a message below to broadcast to everyone on this channel.'}
                </p>
              </div>
            ) : (
              visibleMessages.map((msg) => {
                const isMine = msg.senderId === selfId;
                const timeStr = new Date(msg.timestamp).toLocaleTimeString([], {
                  hour: 'numeric',
                  minute: '2-digit',
                });

                return (
                  <div key={msg.id} className={`flex flex-col ${isMine ? 'items-end' : 'items-start'}`}>
                    <div
                      className={`max-w-[85%] sm:max-w-lg px-4 py-2.5 rounded-2xl border ${
                        isMine
                          ? 'bg-emerald-950/70 border-emerald-500/25 rounded-br-sm text-slate-100'
                          : 'bg-[#162033] border-slate-800 rounded-bl-sm text-slate-100'
                      }`}
                    >
                      {!isMine && !activeTargetPeer && (
                        <p className="text-xs font-semibold text-emerald-400 mb-1">{msg.senderCallsign}</p>
                      )}
                      <p className="text-sm leading-relaxed text-slate-100 break-words">{msg.body}</p>
                      <div className="flex items-center justify-end gap-1.5 text-[11px] text-slate-400 mt-1.5 font-mono">
                        <span>{timeStr}</span>
                        {isMine && (
                          <>
                            <span aria-hidden="true">·</span>
                            {msg.ackStatus === 'queued' ? (
                              <span className="inline-flex items-center gap-1 text-amber-400 font-sans">
                                <Clock className="w-3 h-3" />
                                Queued
                              </span>
                            ) : msg.ackStatus === 'acked' ? (
                              <span className="inline-flex items-center gap-1 text-emerald-400 font-sans">
                                <CheckCheck className="w-3.5 h-3.5" />
                                Delivered
                              </span>
                            ) : (
                              <span className="inline-flex items-center gap-1 text-slate-300 font-sans">
                                <Check className="w-3.5 h-3.5" />
                                Sent
                              </span>
                            )}
                          </>
                        )}
                      </div>
                    </div>
                  </div>
                );
              })
            )}
          </div>

          {sendingFileNotice && (
            <div className="px-5 py-2 bg-emerald-950/40 border-t border-emerald-500/20 text-xs text-emerald-300">
              {sendingFileNotice}
            </div>
          )}

          {/* Clean Message Composer */}
          <form onSubmit={handleSubmit} className="p-3.5 border-t border-slate-800 bg-[#111827]/70 flex items-center gap-2.5">
            <input
              ref={fileInputRef}
              type="file"
              onChange={handleInlineFileUpload}
              className="hidden"
              id="inline-chat-file"
            />
            <label
              htmlFor="inline-chat-file"
              title={
                activeTargetPeer
                  ? `Send private file to ${activeTargetPeer.callsign}`
                  : `Send file to ${selectedChannel}`
              }
              className="min-w-[44px] min-h-[44px] rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 flex items-center justify-center text-slate-300 cursor-pointer transition-colors shrink-0"
            >
              <Paperclip className="w-4 h-4" />
            </label>

            <input
              type="text"
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
              maxLength={220}
              placeholder={
                activeTargetPeer
                  ? `Message ${activeTargetPeer.callsign}...`
                  : `Message ${selectedChannel}...`
              }
              className="flex-1 min-h-[44px] px-4 bg-[#090D16] border border-slate-800 rounded-xl text-sm text-slate-100 placeholder-slate-500 focus:outline-none focus:border-emerald-500"
            />

            <button
              type="submit"
              disabled={!draft.trim() || !wsConnected}
              className="min-h-[44px] px-5 bg-emerald-600 hover:bg-emerald-500 disabled:bg-slate-800 disabled:text-slate-500 text-white font-semibold text-sm rounded-xl flex items-center gap-2 cursor-pointer transition-colors shrink-0"
            >
              <Send className="w-4 h-4" />
              <span className="hidden sm:inline">Send</span>
            </button>
          </form>
        </section>
      </div>
    </div>
  );
};
