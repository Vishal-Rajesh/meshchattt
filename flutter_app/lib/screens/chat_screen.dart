import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/mesh_models.dart';
import '../services/mesh_transport_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  int _hopLimit = 3;
  bool _wantAck = true;
  String? _directTargetId;

  static const List<String> _channels = ['#LongFast', '#Emergency', '#FieldOps'];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleSend(MeshTransportService transport) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    transport.sendMessage(
      body: text,
      targetId: _directTargetId,
      hopLimit: _hopLimit,
      wantAck: _wantAck,
    );
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final visibleMessages = transport.messages.where((m) {
      if (_directTargetId != null) {
        return (m.targetId == _directTargetId && m.senderId == transport.localNodeId) ||
            (m.senderId == _directTargetId && m.targetId == transport.localNodeId);
      }
      return m.targetId == null && m.channel == transport.activeChannel;
    }).toList();

    return Column(
      children: [
        Container(
          color: const Color(0xFF111827),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ..._channels.map((ch) {
                  final selected = _directTargetId == null && transport.activeChannel == ch;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(ch),
                      selected: selected,
                      onSelected: (_) {
                        setState(() => _directTargetId = null);
                        transport.setChannel(ch);
                      },
                    ),
                  );
                }),
                ...transport.nodes.where((n) => n.id != transport.localNodeId).map((node) {
                  final selected = _directTargetId == node.id;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('DM: ${node.callsign}'),
                      selected: selected,
                      onSelected: (_) => setState(() => _directTargetId = node.id),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        Expanded(
          child: visibleMessages.isEmpty
              ? const Center(
                  child: Text(
                    'No mesh packets on this channel yet.\nSend a message to transmit over the mesh.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8)),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: visibleMessages.length,
                  itemBuilder: (context, index) {
                    final msg = visibleMessages[index];
                    final isMine = msg.senderId == transport.localNodeId;
                    return Align(
                      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        constraints: const BoxConstraints(maxWidth: 300),
                        decoration: BoxDecoration(
                          color: isMine ? const Color(0xFF065F46) : const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${msg.senderCallsign} · ${msg.packetId} · TTL ${msg.hopLimit}',
                              style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                            ),
                            const SizedBox(height: 6),
                            Text(msg.body, style: const TextStyle(fontSize: 15, color: Colors.white)),
                            const SizedBox(height: 6),
                            Text(
                              '${DateFormat('HH:mm:ss').format(msg.timestamp)} · ${msg.ackStatus == AckStatus.queued ? "Queued (Store & Forward)" : msg.ackStatus.name.toUpperCase()}',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(top: BorderSide(color: Color(0xFF1E293B))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Hop Limit: $_hopLimit', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                  Expanded(
                    child: Slider(
                      min: 1,
                      max: 7,
                      divisions: 6,
                      value: _hopLimit.toDouble(),
                      onChanged: (v) => setState(() => _hopLimit = v.round()),
                    ),
                  ),
                  FilterChip(
                    label: const Text('Want ACK', style: TextStyle(fontSize: 12)),
                    selected: _wantAck,
                    onSelected: (v) => setState(() => _wantAck = v),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLength: 200,
                      decoration: InputDecoration(
                        hintText: _directTargetId != null ? 'Direct encrypted message...' : 'Broadcast to ${transport.activeChannel}...',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF090D16),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      onSubmitted: (_) => _handleSend(transport),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () => _handleSend(transport),
                      icon: const Icon(Icons.send, size: 18),
                      label: const Text('Send'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
