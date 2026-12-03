import { useCallback, useEffect, useRef, useState } from 'react';
import { LiveMeshMessage, LiveSharedFile, MeshPeer } from '../types';

const PURE_LORA_MAX_BYTES = 25 * 1024;
const PURE_LORA_MTU = 200;
const HYBRID_CHUNK_SIZE = 48 * 1024;

async function computeSha256Hex(buffer: ArrayBuffer): Promise<string> {
  const hashBuffer = await crypto.subtle.digest('SHA-256', buffer);
  return Array.from(new Uint8Array(hashBuffer))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function arrayBufferToBase64(bytes: Uint8Array): string {
  let binary = '';
  const chunkSize = 0x8000;
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

function base64ToUint8Array(b64: string): Uint8Array {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

export function useMeshSocket() {
  const [wsConnected, setWsConnected] = useState(false);
  const [selfId, setSelfId] = useState<string>('');
  const [callsign, setCallsign] = useState<string>(() => {
    const suffix = Math.floor(10 + Math.random() * 89);
    return `Web User ${suffix}`;
  });
  const [isOffline, setIsOffline] = useState(false);
  const [peers, setPeers] = useState<MeshPeer[]>([]);
  const [messages, setMessages] = useState<LiveMeshMessage[]>([]);
  const [files, setFiles] = useState<LiveSharedFile[]>([]);
  const [logs, setLogs] = useState<string[]>([]);
  const [fileError, setFileError] = useState<string | null>(null);
  const [unreadCounts, setUnreadCounts] = useState<Record<string, number>>({});

  const wsRef = useRef<WebSocket | null>(null);
  const reconnectTimerRef = useRef<number | null>(null);
  const incomingBuffersRef = useRef<Map<string, { meta: LiveSharedFile; chunks: (Uint8Array | null)[] }>>(new Map());
  const callsignRef = useRef(callsign);
  const isOfflineRef = useRef(isOffline);
  const selfIdRef = useRef(selfId);
  const activeConversationRef = useRef<string>('#LongFast');

  useEffect(() => {
    callsignRef.current = callsign;
  }, [callsign]);

  useEffect(() => {
    isOfflineRef.current = isOffline;
  }, [isOffline]);

  useEffect(() => {
    selfIdRef.current = selfId;
  }, [selfId]);

  const appendLog = useCallback((entry: string) => {
    setLogs((prev) => [entry, ...prev].slice(0, 40));
  }, []);

  const markRead = useCallback((conversationKey: string) => {
    activeConversationRef.current = conversationKey;
    setUnreadCounts((prev) => {
      if (!prev[conversationKey]) return prev;
      const next = { ...prev };
      delete next[conversationKey];
      return next;
    });
  }, []);

  useEffect(() => {
    let unmounted = false;

    const connect = () => {
      if (unmounted) return;
      const proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
      const ws = new WebSocket(`${proto}//${window.location.host}/ws`);
      wsRef.current = ws;

      ws.onopen = () => {
        setWsConnected(true);
        ws.send(
          JSON.stringify({
            type: 'peer:join',
            callsign: callsignRef.current,
            role: 'web',
            online: !isOfflineRef.current,
          })
        );
        appendLog('Connected to MeshChat relay.');
      };

      ws.onmessage = async (event) => {
        try {
          const data = JSON.parse(event.data);
          if (data.type === 'state:sync') {
            setSelfId(data.selfId);
            selfIdRef.current = data.selfId;
            setPeers(Array.isArray(data.peers) ? data.peers : []);
            setMessages(Array.isArray(data.messages) ? data.messages : []);
            if (Array.isArray(data.files)) {
              setFiles(
                data.files.map((f: LiveSharedFile) => ({
                  ...f,
                  blobUrl: f.receivedChunks >= f.totalChunks ? `/api/mesh/files/${encodeURIComponent(f.id)}` : undefined,
                  verified: f.receivedChunks >= f.totalChunks,
                }))
              );
            }
            appendLog(`Synced ${(data.peers || []).length} people and ${(data.messages || []).length} messages.`);
          } else if (data.type === 'peers:updated') {
            setPeers(Array.isArray(data.peers) ? data.peers : []);
          } else if (data.type === 'message:received') {
            const incoming: LiveMeshMessage = data.message;
            let isBrandNew = false;
            setMessages((prev) => {
              const idx = prev.findIndex((m) => m.id === incoming.id);
              if (idx >= 0) {
                const next = [...prev];
                next[idx] = incoming;
                return next;
              }
              isBrandNew = true;
              return [...prev, incoming];
            });

            if (isBrandNew && incoming.senderId !== selfIdRef.current) {
              const convKey = incoming.targetId ? incoming.senderId : incoming.channel;
              if (activeConversationRef.current !== convKey) {
                setUnreadCounts((prev) => ({
                  ...prev,
                  [convKey]: (prev[convKey] || 0) + 1,
                }));
              }
            }

            appendLog(`Message from ${incoming.senderCallsign} · ${incoming.ackStatus}`);
          } else if (data.type === 'file:manifest') {
            const manifest: LiveSharedFile = {
              id: data.id,
              fileName: data.fileName,
              mimeType: data.mimeType || 'application/octet-stream',
              sizeBytes: data.sizeBytes,
              sha256: data.sha256,
              senderId: data.senderId,
              senderCallsign: data.senderCallsign,
              targetId: data.targetId || null,
              targetCallsign: data.targetCallsign || null,
              mode: data.mode,
              totalChunks: data.totalChunks,
              receivedChunks: 0,
              timestamp: Date.now(),
            };
            incomingBuffersRef.current.set(manifest.id, {
              meta: manifest,
              chunks: new Array(manifest.totalChunks).fill(null),
            });
            setFiles((prev) => (prev.some((f) => f.id === manifest.id) ? prev : [manifest, ...prev]));
            appendLog(`Receiving file: ${manifest.fileName}`);
          } else if (data.type === 'file:chunk') {
            const buf = incomingBuffersRef.current.get(data.id);
            if (!buf) return;
            const idx = Number(data.index);
            if (idx < 0 || idx >= buf.chunks.length) return;
            buf.chunks[idx] = base64ToUint8Array(data.data);
            const receivedCount = buf.chunks.filter(Boolean).length;

            let blobUrl: string | undefined;
            let verified = false;
            if (receivedCount === buf.meta.totalChunks) {
              const parts = buf.chunks as Uint8Array[];
              const totalLen = parts.reduce((acc, p) => acc + p.length, 0);
              const combined = new Uint8Array(totalLen);
              let offset = 0;
              for (const part of parts) {
                combined.set(part, offset);
                offset += part.length;
              }
              const actualHash = await computeSha256Hex(combined.buffer);
              verified = actualHash === buf.meta.sha256;
              const blob = new Blob([combined], { type: buf.meta.mimeType });
              blobUrl = URL.createObjectURL(blob);
              appendLog(`File ${buf.meta.fileName} ready (${verified ? 'verified' : 'checksum mismatch'})`);
            }

            setFiles((prev) =>
              prev.map((item) =>
                item.id === data.id
                  ? {
                      ...item,
                      receivedChunks: receivedCount,
                      blobUrl: blobUrl || item.blobUrl,
                      verified: verified || item.verified,
                    }
                  : item
              )
            );
          }
        } catch (err) {
          console.error('WS parse error:', err);
        }
      };

      ws.onclose = () => {
        setWsConnected(false);
        if (!unmounted) {
          reconnectTimerRef.current = window.setTimeout(connect, 2000);
        }
      };
    };

    connect();

    return () => {
      unmounted = true;
      if (reconnectTimerRef.current) clearTimeout(reconnectTimerRef.current);
      wsRef.current?.close();
    };
  }, [appendLog]);

  const updateCallsign = useCallback((nextName: string) => {
    const clean = nextName.trim().slice(0, 28);
    if (!clean) return;
    setCallsign(clean);
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(
        JSON.stringify({
          type: 'peer:update',
          callsign: clean,
          online: !isOfflineRef.current,
        })
      );
    }
  }, []);

  const toggleOffline = useCallback(() => {
    setIsOffline((prev) => {
      const next = !prev;
      if (wsRef.current?.readyState === WebSocket.OPEN) {
        wsRef.current.send(
          JSON.stringify({
            type: 'peer:update',
            callsign: callsignRef.current,
            online: !next,
          })
        );
      }
      appendLog(next ? 'Status set to Offline (Store-and-Forward active).' : 'Status set to Online.');
      return next;
    });
  }, [appendLog]);

  const sendMessage = useCallback(
    (opts: { body: string; channel: string; targetId?: string | null; hopLimit: number; wantAck: boolean }) => {
      const trimmed = opts.body.trim();
      if (!trimmed || wsRef.current?.readyState !== WebSocket.OPEN) return;
      const packetId = `PKT-${Math.floor(1000 + Math.random() * 9000)}`;
      wsRef.current.send(
        JSON.stringify({
          type: 'message:send',
          packetId,
          senderCallsign: callsignRef.current,
          channel: opts.channel,
          targetId: opts.targetId || null,
          body: trimmed,
          hopLimit: opts.hopLimit,
          wantAck: opts.wantAck,
        })
      );
      appendLog(`Sent message to ${opts.targetId ? 'private chat' : opts.channel}`);
    },
    [appendLog]
  );

  const sendFile = useCallback(
    async (
      file: File,
      mode: 'hybrid' | 'pure-lora',
      recipient?: { targetId?: string | null; targetCallsign?: string | null }
    ) => {
      setFileError(null);
      if (wsRef.current?.readyState !== WebSocket.OPEN) {
        setFileError('Not connected yet. Reconnecting...');
        return false;
      }
      if (file.size === 0) {
        setFileError('Selected file is empty.');
        return false;
      }
      if (file.size > 10 * 1024 * 1024) {
        setFileError('File exceeds 10 MB limit.');
        return false;
      }
      if (mode === 'pure-lora' && file.size > PURE_LORA_MAX_BYTES) {
        setFileError(
          `${file.name} (${(file.size / 1024).toFixed(1)} KB) exceeds the 25 KB LoRa limit. Switch to Fast Wi-Fi mode.`
        );
        return false;
      }

      const arrayBuf = await file.arrayBuffer();
      const sha256 = await computeSha256Hex(arrayBuf);
      const bytes = new Uint8Array(arrayBuf);
      const chunkSize = mode === 'pure-lora' ? PURE_LORA_MTU : HYBRID_CHUNK_SIZE;
      const totalChunks = Math.max(1, Math.ceil(bytes.length / chunkSize));
      const id = `FILE-${Date.now()}-${Math.floor(100 + Math.random() * 899)}`;

      wsRef.current.send(
        JSON.stringify({
          type: 'file:manifest',
          id,
          fileName: file.name,
          mimeType: file.type || 'application/octet-stream',
          sizeBytes: file.size,
          sha256,
          senderCallsign: callsignRef.current,
          targetId: recipient?.targetId || null,
          targetCallsign: recipient?.targetCallsign || null,
          mode,
          totalChunks,
        })
      );

      for (let i = 0; i < totalChunks; i++) {
        const start = i * chunkSize;
        const end = Math.min(bytes.length, start + chunkSize);
        const slice = bytes.subarray(start, end);
        wsRef.current.send(
          JSON.stringify({
            type: 'file:chunk',
            id,
            index: i,
            data: arrayBufferToBase64(slice),
          })
        );
        await new Promise((r) => setTimeout(r, mode === 'pure-lora' ? 35 : 15));
      }
      return true;
    },
    []
  );

  return {
    wsConnected,
    selfId,
    callsign,
    isOffline,
    peers,
    messages,
    files,
    logs,
    fileError,
    unreadCounts,
    markRead,
    setFileError,
    updateCallsign,
    toggleOffline,
    sendMessage,
    sendFile,
  };
}
