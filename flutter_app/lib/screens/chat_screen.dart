import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/mesh_models.dart';
import '../services/hybrid_file_service.dart';
import '../services/mesh_transport_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  int _hopLimit = 3;
  bool _wantAck = true;
  String _searchQuery = '';

  static const List<Map<String, String>> _channels = [
    {'id': '#LongFast', 'subtitle': 'Public mesh broadcast'},
    {'id': '#Emergency', 'subtitle': 'Urgent alerts & SOS'},
    {'id': '#FieldOps', 'subtitle': 'Team coordination'},
  ];

  static const List<Color> _avatarPalette = [
    Color(0xFF10B981),
    Color(0xFF6366F1),
    Color(0xFF0EA5E9),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
  ];

  @override
  void dispose() {
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _avatarColor(String name) {
    final code = name.runes.fold<int>(0, (a, b) => a + b);
    return _avatarPalette[code % _avatarPalette.length];
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  void _handleSend(MeshTransportService transport) {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    transport.sendMessage(
      body: text,
      targetId: transport.activeDirectPeerId,
      hopLimit: _hopLimit,
      wantAck: _wantAck,
    );
    _msgCtrl.clear();
  }

  void _showRoutingSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121A2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Delivery Preferences',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Control how many phones can relay your message and whether to request a delivery receipt.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Relay Hop Limit', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('$_hopLimit hops', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w600)),
                    ],
                  ),
                  Slider(
                    min: 1,
                    max: 7,
                    divisions: 6,
                    value: _hopLimit.toDouble(),
                    onChanged: (v) {
                      setSheetState(() {});
                      setState(() => _hopLimit = v.round());
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Delivery Confirmation (ACK)', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Show Delivered checkmark when received', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    value: _wantAck,
                    onChanged: (v) {
                      setSheetState(() {});
                      setState(() => _wantAck = v);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final fileService = context.read<HybridFileService>();

    if (!transport.isViewingConversation) {
      return _buildInboxView(context, transport);
    }
    return _buildConversationView(context, transport, fileService);
  }

  Widget _buildInboxView(BuildContext context, MeshTransportService transport) {
    final q = _searchQuery.toLowerCase();
    final people = transport.nodes
        .where((n) => n.id != transport.localNodeId && (q.isEmpty || n.callsign.toLowerCase().contains(q)))
        .toList();

    final filteredChannels = _channels
        .where((c) => q.isEmpty || c['id']!.toLowerCase().contains(q))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _searchQuery = v.trim()),
          decoration: InputDecoration(
            hintText: 'Search people or channels...',
            prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF94A3B8)),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'People · 1-to-1 Chat',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFFCBD5E1)),
            ),
            Text(
              '${people.length} nearby',
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (people.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF121A2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              children: [
                const Icon(Icons.person_search_rounded, size: 32, color: Color(0xFF64748B)),
                const SizedBox(height: 10),
                const Text(
                  'No other people connected yet',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Host a nearby connection or join another phone by name in the Connect tab.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: () => transport.setTabIndex(3),
                  icon: const Icon(Icons.settings_input_antenna_rounded, size: 18),
                  label: const Text('Find Nearby People'),
                ),
              ],
            ),
          )
        else
          ...people.map((person) {
            final dmMsgs = transport.messages.where((m) =>
                (m.senderId == transport.localNodeId && m.targetId == person.id) ||
                (m.senderId == person.id && m.targetId == transport.localNodeId));
            final lastMsg = dmMsgs.isNotEmpty ? dmMsgs.last : null;
            final unread = transport.unreadCountFor(person.id);
            final color = _avatarColor(person.callsign);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF121A2B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => transport.openDirectChat(person.id),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: color,
                            child: Text(
                              _initials(person.callsign),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: person.online ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                border: Border.all(color: const Color(0xFF121A2B), width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    person.callsign,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                  ),
                                ),
                                if (lastMsg != null)
                                  Text(
                                    DateFormat('h:mm a').format(lastMsg.timestamp),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    lastMsg != null
                                        ? (lastMsg.senderId == transport.localNodeId ? 'You: ${lastMsg.body}' : lastMsg.body)
                                        : (person.online ? 'Tap to start 1-to-1 private chat' : 'Offline · Messages queue until back'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                  ),
                                ),
                                if (unread > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$unread',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF041F15),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 20),
        const Text(
          'Channels · Group Broadcast',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFFCBD5E1)),
        ),
        const SizedBox(height: 10),
        ...filteredChannels.map((ch) {
          final id = ch['id']!;
          final chMsgs = transport.messages.where((m) => m.targetId == null && m.channel == id);
          final lastMsg = chMsgs.isNotEmpty ? chMsgs.last : null;
          final unread = transport.unreadCountFor(id);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF121A2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => transport.openChannelChat(id),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.tag_rounded, color: Color(0xFF10B981), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(id, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              if (lastMsg != null)
                                Text(
                                  DateFormat('h:mm a').format(lastMsg.timestamp),
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  lastMsg != null ? '${lastMsg.senderCallsign}: ${lastMsg.body}' : ch['subtitle']!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                ),
                              ),
                              if (unread > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$unread',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF041F15),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildConversationView(
    BuildContext context,
    MeshTransportService transport,
    HybridFileService fileService,
  ) {
    final targetId = transport.activeDirectPeerId;
    final peer = targetId != null ? transport.peerById(targetId) : null;
    final isDirect = targetId != null;

    final visibleMessages = transport.messages.where((m) {
      if (isDirect) {
        return (m.targetId == targetId && m.senderId == transport.localNodeId) ||
            (m.senderId == targetId && m.targetId == transport.localNodeId);
      }
      return m.targetId == null && m.channel == transport.activeChannel;
    }).toList();

    final title = isDirect ? (peer?.callsign ?? 'Direct Chat') : transport.activeChannel;
    final subtitle = isDirect
        ? (peer?.online == true ? 'Online · Private 1-to-1' : 'Offline · Messages queue until back')
        : 'Group broadcast channel';

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF121A2B),
            border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: transport.closeConversation,
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back to messages',
              ),
              if (isDirect)
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _avatarColor(title),
                  child: Text(
                    _initials(title),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                )
              else
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.tag_rounded, color: Color(0xFF10B981), size: 18),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    Text(
                      subtitle,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDirect && peer?.online == true ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _showRoutingSheet(context),
                icon: const Icon(Icons.tune_rounded, color: Color(0xFF94A3B8)),
                tooltip: 'Delivery preferences',
              ),
            ],
          ),
        ),
        Expanded(
          child: visibleMessages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isDirect ? Icons.lock_outline_rounded : Icons.forum_outlined,
                          size: 36,
                          color: const Color(0xFF475569),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isDirect ? 'Private chat with $title' : 'Welcome to $title',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isDirect
                              ? 'Messages and files sent here go directly between you and $title.'
                              : 'Send a message to broadcast to everyone tuned into this channel.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  itemCount: visibleMessages.length,
                  itemBuilder: (context, index) {
                    final msg = visibleMessages[index];
                    final isMine = msg.senderId == transport.localNodeId;
                    final statusLabel = msg.ackStatus == AckStatus.queued
                        ? 'Queued'
                        : (msg.ackStatus == AckStatus.acked ? 'Delivered' : 'Sent');

                    return Align(
                      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                        decoration: BoxDecoration(
                          color: isMine ? const Color(0xFF064E3B) : const Color(0xFF1A2438),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(isMine ? 18 : 4),
                            bottomRight: Radius.circular(isMine ? 4 : 18),
                          ),
                          border: Border.all(
                            color: isMine ? const Color(0x4D10B981) : const Color(0xFF26334D),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMine && !isDirect) ...[
                              Text(
                                msg.senderCallsign,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _avatarColor(msg.senderCallsign),
                                ),
                              ),
                              const SizedBox(height: 3),
                            ],
                            Text(
                              msg.body,
                              style: const TextStyle(fontSize: 15, height: 1.35, color: Color(0xFFF8FAFC)),
                            ),
                            const SizedBox(height: 5),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  DateFormat('h:mm a').format(msg.timestamp),
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                ),
                                if (isMine) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    msg.ackStatus == AckStatus.queued
                                        ? Icons.schedule_rounded
                                        : (msg.ackStatus == AckStatus.acked
                                            ? Icons.done_all_rounded
                                            : Icons.check_rounded),
                                    size: 13,
                                    color: msg.ackStatus == AckStatus.queued
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFF34D399),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    statusLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: msg.ackStatus == AckStatus.queued
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            border: Border(top: BorderSide(color: Color(0xFF1E293B))),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: isDirect ? 'Send private file to $title' : 'Send file',
                onPressed: () async {
                  final ok = await fileService.pickAndSendFile(
                    channel: transport.socketChannel,
                    senderId: transport.localNodeId,
                    senderCallsign: transport.callsign,
                    mode: TransferMode.hybridDualBand,
                    targetId: peer?.id,
                    targetCallsign: peer?.callsign,
                  );
                  if (context.mounted && !ok && fileService.lastError != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(fileService.lastError!)),
                    );
                  } else if (context.mounted && ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isDirect ? 'Sending private file to $title...' : 'Sending file to nearby people...',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF94A3B8)),
              ),
              Expanded(
                child: TextField(
                  controller: _msgCtrl,
                  maxLength: 220,
                  decoration: InputDecoration(
                    hintText: isDirect ? 'Message $title...' : 'Message $title...',
                    counterText: '',
                    filled: true,
                    fillColor: const Color(0xFF090E1A),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFF10B981)),
                    ),
                  ),
                  onSubmitted: (_) => _handleSend(transport),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: const CircleBorder(),
                  ),
                  onPressed: () => _handleSend(transport),
                  child: const Icon(Icons.send_rounded, size: 20),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
