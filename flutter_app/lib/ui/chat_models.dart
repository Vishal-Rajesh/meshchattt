import 'dart:io';
import 'dart:typed_data';

class ChatContact {
  final String id, name;
  final bool online;
  const ChatContact({
    required this.id,
    required this.name,
    this.online = false,
  });
}

class UiFile {
  final String name;
  final int size;
  final Uint8List? bytes;
  final String? path;
  const UiFile({required this.name, required this.size, this.bytes, this.path});

  Future<Uint8List> read() async {
    if (size > 10 * 1024 * 1024) {
      throw const FormatException('Select a file up to 10 MiB.');
    }
    if (bytes != null) return bytes!;
    if (path == null) throw const FormatException('Select a readable file.');
    final file = File(path!);
    if (await file.length() > 10 * 1024 * 1024) {
      throw const FormatException('Select a file up to 10 MiB.');
    }
    return file.readAsBytes();
  }
}
