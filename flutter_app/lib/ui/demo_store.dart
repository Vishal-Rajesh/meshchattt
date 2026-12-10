// Review-only fixtures and ephemeral UI state. No production service imports,
// persistence, discovery, routing, network traffic, or simulated server replies.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class ChatContact {
  final String id, name;
  final bool online, demo;
  const ChatContact({
    required this.id,
    required this.name,
    this.online = false,
    this.demo = false,
  });
}

class UiFile {
  final String name;
  final int size;
  final Uint8List? bytes;
  final String? path;
  const UiFile({required this.name, required this.size, this.bytes, this.path});
  Future<Uint8List> read() async {
    if (bytes != null) return bytes!;
    if (path == null) throw const FormatException('Select a readable file.');
    final file = File(path!);
    if (await file.length() > 10 * 1024 * 1024) {
      throw const FormatException('Select a file up to 10 MiB.');
    }
    return file.readAsBytes();
  }

  static UiFile sample() {
    final bytes = Uint8List.fromList(
      utf8.encode(
        'Notes\n\nRemember to bring your notebook.\nSee you at 4 pm!\n',
      ),
    );
    return UiFile(name: 'Notes.txt', size: bytes.length, bytes: bytes);
  }
}

enum DemoTransferState { sending, receiving, completed, failed }

class DemoTransfer {
  final String id, contactId;
  final UiFile file;
  final bool incoming;
  DemoTransferState state;
  double progress;
  DemoTransfer({
    required this.id,
    required this.contactId,
    required this.file,
    this.incoming = false,
    this.state = DemoTransferState.sending,
    this.progress = 0,
  });
}

class DemoMessage {
  final String body;
  final DateTime time;
  final bool mine;
  final DemoTransfer? attachment;
  const DemoMessage({
    required this.body,
    required this.time,
    this.mine = false,
    this.attachment,
  });
}

class DemoStore extends ChangeNotifier {
  final contacts = const [
    ChatContact(id: 'demo-1', name: 'Person 1', online: true, demo: true),
    ChatContact(id: 'demo-2', name: 'Person 2', online: true, demo: true),
    ChatContact(id: 'demo-3', name: 'Person 3', demo: true),
    ChatContact(id: 'demo-4', name: 'Person 4', demo: true),
    ChatContact(id: 'demo-5', name: 'Person 5', online: true, demo: true),
  ];
  final Map<String, List<DemoMessage>> conversations = {};
  final unread = <String, int>{'demo-1': 2, 'demo-2': 1};
  final List<DemoTransfer> transfers = [];
  Timer? _timer;
  int _sequence = 0;

  DemoStore() {
    final now = DateTime.now();
    conversations['demo-1'] = [
      DemoMessage(
        body: 'Hey! Are you nearby?',
        time: now.subtract(const Duration(minutes: 14)),
      ),
      DemoMessage(
        body: 'Yes, I am here. How are you?',
        mine: true,
        time: now.subtract(const Duration(minutes: 12)),
      ),
      DemoMessage(
        body: 'Great! Can you send me the notes?',
        time: now.subtract(const Duration(minutes: 4)),
      ),
    ];
    conversations['demo-2'] = [
      DemoMessage(
        body: 'I sent you a file. Take a look!',
        time: now.subtract(const Duration(minutes: 22)),
      ),
    ];
    conversations['demo-3'] = [
      DemoMessage(
        body: 'See you soon!',
        mine: true,
        time: now.subtract(const Duration(hours: 1)),
      ),
    ];
    final received = DemoTransfer(
      id: 'sample-received',
      contactId: 'demo-2',
      file: UiFile.sample(),
      incoming: true,
      state: DemoTransferState.completed,
      progress: 1,
    );
    transfers.addAll([
      received,
      DemoTransfer(
        id: 'sample-sending',
        contactId: 'demo-1',
        file: UiFile.sample(),
        progress: .35,
      ),
      DemoTransfer(
        id: 'sample-receiving',
        contactId: 'demo-3',
        file: UiFile.sample(),
        incoming: true,
        state: DemoTransferState.receiving,
        progress: .6,
      ),
      DemoTransfer(
        id: 'sample-failed',
        contactId: 'demo-4',
        file: UiFile.sample(),
        state: DemoTransferState.failed,
        progress: .2,
      ),
    ]);
    conversations['demo-2']!.add(
      DemoMessage(
        body: '',
        time: now.subtract(const Duration(minutes: 20)),
        attachment: received,
      ),
    );
  }

  List<DemoMessage> messages(String id) => conversations[id] ?? [];
  void markRead(String id) {
    if ((unread.remove(id) ?? 0) > 0) notifyListeners();
  }

  void send(String id, String text) {
    if (text.trim().isEmpty) return;
    (conversations[id] ??= []).add(
      DemoMessage(body: text.trim(), time: DateTime.now(), mine: true),
    );
    notifyListeners();
  }

  void attach(String id, UiFile file) {
    final transfer = DemoTransfer(
      id: 'local-${_sequence++}',
      contactId: id,
      file: file,
    );
    transfers.insert(0, transfer);
    (conversations[id] ??= []).add(
      DemoMessage(
        body: '',
        time: DateTime.now(),
        mine: true,
        attachment: transfer,
      ),
    );
    _animate();
    notifyListeners();
  }

  void retry(DemoTransfer transfer) {
    transfer.state = transfer.incoming
        ? DemoTransferState.receiving
        : DemoTransferState.sending;
    transfer.progress = 0;
    _animate();
    notifyListeners();
  }

  void fail(DemoTransfer transfer) {
    transfer.state = DemoTransferState.failed;
    notifyListeners();
  }

  void _animate() {
    _timer ??= Timer.periodic(const Duration(milliseconds: 450), (_) {
      var active = false;
      for (final transfer in transfers) {
        if (transfer.state == DemoTransferState.sending ||
            transfer.state == DemoTransferState.receiving) {
          transfer.progress = (transfer.progress + .12).clamp(0, 1);
          if (transfer.progress >= 1) {
            transfer.state = DemoTransferState.completed;
          } else {
            active = true;
          }
        }
      }
      if (!active) {
        _timer?.cancel();
        _timer = null;
      }
      notifyListeners();
    });
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    conversations.clear();
    unread.clear();
    transfers.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
