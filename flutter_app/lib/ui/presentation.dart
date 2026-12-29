import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const canvas = Colors.white;
const ink = Color(0xff1c2927);
const panel = Color(0xfff4f7f6);
const mint = Color(0xff146b50);
const muted = Color(0xff5e6d68);
const line = Color(0xffdce5e0);
const accentSurface = Color(0xffe6f3ec);
const warning = Color(0xff8b5700);

ThemeData get meshLightTheme => ThemeData(
  brightness: Brightness.light,
  useMaterial3: true,
  scaffoldBackgroundColor: canvas,
  colorScheme: const ColorScheme.light(
    primary: mint,
    onPrimary: Colors.white,
    secondary: mint,
    onSecondary: Colors.white,
    primaryContainer: accentSurface,
    onPrimaryContainer: mint,
    secondaryContainer: accentSurface,
    onSecondaryContainer: mint,
    surface: canvas,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
    error: Color(0xffb3261e),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: canvas,
    foregroundColor: ink,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    systemOverlayStyle: SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: canvas,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  ),
  dividerTheme: const DividerThemeData(color: line, thickness: .7),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: mint,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: panel,
    hintStyle: const TextStyle(color: muted, fontSize: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: mint),
    ),
  ),
  cardTheme: CardThemeData(
    color: canvas,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: line, width: .7),
    ),
  ),
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: canvas,
    indicatorColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: canvas,
    surfaceTintColor: Colors.transparent,
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: ink,
    contentTextStyle: TextStyle(color: Colors.white),
  ),
);

class AccentIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  const AccentIcon(this.icon, {super.key, this.size = 24});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
    decoration: BoxDecoration(
      color: accentSurface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Icon(icon, size: size, color: mint),
  );
}

class PrimaryIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  const PrimaryIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: mint,
      foregroundColor: Colors.white,
      disabledBackgroundColor: panel,
      disabledForegroundColor: muted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    icon: Icon(icon),
  );
}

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
        Container(
          padding: const EdgeInsets.all(1),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: mint),
          child: CircleAvatar(
            radius: radius,
            backgroundColor: accentSurface,
            foregroundColor: mint,
            child: name.trim().isEmpty
                ? Icon(Icons.person_outline_rounded, size: radius * 1.05)
                : Text(
                    name.trim().characters.first.toUpperCase(),
                    style: TextStyle(
                      fontSize: radius * .8,
                      fontWeight: FontWeight.w600,
                    ),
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
                border: Border.all(color: canvas, width: 2.5),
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
