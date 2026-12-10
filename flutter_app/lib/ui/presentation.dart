import 'package:flutter/material.dart';

const ink = Color(0xff10151d);
const panel = Color(0xff1b2330);
const mint = Color(0xff8be8c2);
const muted = Color(0xffa5b1c2);

/// Presentation-only fallback. Never substitute these labels in wire packets.
String displayName(Object? value, {String fallback = 'Nearby person'}) {
  final name = value?.toString().trim() ?? '';
  final address = RegExp(
    r'(?:(?:\d{1,3}\.){3}\d{1,3}|(?:[a-fA-F0-9]{0,4}:){2,}[a-fA-F0-9:]*)',
  );
  return name.isEmpty || address.hasMatch(name) ? fallback : name;
}

String clockLabel(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

String fileType(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 || dot == name.length - 1
      ? 'FILE'
      : name.substring(dot + 1).toUpperCase();
}

String fileSize(int bytes) => bytes < 1024
    ? '$bytes B'
    : bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(1)} KiB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';

class ProfileAvatar extends StatelessWidget {
  final String name;
  final bool? online;
  final double radius;
  const ProfileAvatar({
    super.key,
    required this.name,
    this.online,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: online == null ? name : '$name, ${online! ? 'online' : 'offline'}',
    child: Stack(
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xff304d45),
          foregroundColor: mint,
          child: Text(
            name.trim().isEmpty
                ? '?'
                : name.trim().characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: radius * .8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (online != null)
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: online! ? mint : muted,
                shape: BoxShape.circle,
                border: Border.all(color: ink, width: 2.5),
              ),
            ),
          ),
      ],
    ),
  );
}

class UiEmptyState extends StatelessWidget {
  final IconData icon;
  final String title, description;
  const UiEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 44, color: mint),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.5),
        ),
      ],
    ),
  );
}
