import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'presentation.dart';
import '../core/mesh_service.dart';

const voiceChannel = MethodChannel('meshchat/voice');

String voiceTime(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String audioError(Object error) => error is MissingPluginException
    ? 'Voice messages are available in the Android app.'
    : error is PlatformException
    ? error.message ?? 'Audio unavailable. Please retry.'
    : error is FormatException
    ? error.message
    : 'Could not complete the voice message. Check your connection and retry.';

/// Fetches verified audio only after an explicit tap. One native player at a time.
class VoiceNotePlayer extends StatefulWidget {
  final String id;
  final int durationMs;
  final Future<Uint8List> Function() load;
  const VoiceNotePlayer({
    super.key,
    required this.id,
    required this.durationMs,
    required this.load,
  });
  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer>
    with WidgetsBindingObserver {
  Timer? timer;
  bool playing = false, busy = false;
  int position = 0;
  late int duration = widget.durationMs;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> toggle() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (playing) {
        await voiceChannel.invokeMethod<void>('stopPlayback', {
          'id': widget.id,
        });
        timer?.cancel();
        if (mounted) {
          setState(() {
            playing = false;
            position = 0;
          });
        }
      } else {
        final bytes = await widget.load();
        if (!mounted) return;
        final length = await voiceChannel.invokeMethod<int>('play', {
          'id': widget.id,
          'bytes': bytes,
        });
        if (!mounted) {
          await voiceChannel.invokeMethod<void>('stopPlayback', {
            'id': widget.id,
          });
          return;
        }
        setState(() {
          playing = true;
          position = 0;
          duration = length ?? duration;
        });
        timer?.cancel();
        timer = Timer.periodic(
          const Duration(milliseconds: 250),
          (_) => unawaited(updatePosition()),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(audioError(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> updatePosition() async {
    try {
      final state = await voiceChannel.invokeMapMethod<String, dynamic>(
        'position',
        {'id': widget.id},
      );
      if (!mounted) return;
      final active = state?['playing'] == true;
      if (!active) timer?.cancel();
      setState(() {
        playing = active;
        position = active ? (state?['position'] as int? ?? 0) : 0;
      });
    } catch (_) {
      timer?.cancel();
      if (mounted) setState(() => playing = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      timer?.cancel();
      if (mounted) {
        setState(() {
          playing = false;
          position = 0;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    unawaited(
      voiceChannel
          .invokeMethod<void>('stopPlayback', {'id': widget.id})
          .catchError((_) {}),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 260,
    child: Row(
      children: [
        PrimaryIconButton(
          icon: playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
          tooltip: playing ? 'Stop voice message' : 'Play voice message',
          onPressed: busy ? null : toggle,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Voice message',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: duration > 0 ? (position / duration).clamp(0, 1) : 0,
                minHeight: 3,
                color: mint,
                backgroundColor: line,
                borderRadius: BorderRadius.circular(4),
                semanticsLabel: 'Voice message playback progress',
              ),
              const SizedBox(height: 5),
              Text(
                busy
                    ? 'Loading audio…'
                    : '${voiceTime(playing ? position : duration)} · Audio',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class VoiceTransferNote extends StatefulWidget {
  final MeshService service;
  final Map<String, dynamic> transfer;
  const VoiceTransferNote({
    super.key,
    required this.service,
    required this.transfer,
  });
  @override
  State<VoiceTransferNote> createState() => _VoiceTransferNoteState();
}

class _VoiceTransferNoteState extends State<VoiceTransferNote> {
  bool busy = false;
  Future<void> approve(bool accept) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.service.approveFile(widget.transfer['id'], accept);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(audioError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transfer;
    final canPlay =
        t['path'] != null &&
        (t['incoming'] == false || t['status'] == 'Verified');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (canPlay)
          VoiceNotePlayer(
            id: t['id'],
            durationMs: t['durationMs'] as int? ?? 0,
            load: () => widget.service.exportFile(t['id']),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.graphic_eq_rounded, color: mint),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Voice message · ${voiceTime(t['durationMs'] as int? ?? 0)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        if (t['status'] == 'Receiving' || t['status'] == 'Sending') ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: (t['progress'] as num?)?.toDouble() ?? 0,
            semanticsLabel: 'Voice message transfer progress',
          ),
        ],
        if (t['status'] == 'Awaiting your approval') ...[
          const SizedBox(height: 12),
          const Text(
            'Accept to download and listen.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: busy ? null : () => approve(false),
                child: const Text('Decline'),
              ),
              FilledButton.tonal(
                onPressed: busy ? null : () => approve(true),
                child: Text(busy ? 'Please wait…' : 'Accept voice message'),
              ),
            ],
          ),
        ],
        if (t['incoming'] == true &&
            t['status'] != 'Verified' &&
            t['status'] != 'Awaiting your approval') ...[
          const SizedBox(height: 8),
          Text(
            t['status'] as String,
            style: const TextStyle(color: muted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class VoiceRecorderSheet extends StatefulWidget {
  final Future<void> Function(Uint8List bytes, int durationMs) onSend;
  const VoiceRecorderSheet({super.key, required this.onSend});
  @override
  State<VoiceRecorderSheet> createState() => _VoiceRecorderSheetState();
}

class _VoiceRecorderSheetState extends State<VoiceRecorderSheet>
    with WidgetsBindingObserver {
  final watch = Stopwatch();
  Timer? timer;
  Uint8List? draft;
  int duration = 0;
  bool recording = false, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> start() async {
    if (busy || recording) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await voiceChannel.invokeMethod<void>('start');
      if (!mounted) {
        await voiceChannel.invokeMethod<void>('cancel');
        return;
      }
      watch.reset();
      watch.start();
      setState(() {
        recording = true;
        duration = 0;
        draft = null;
      });
      timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => duration = watch.elapsedMilliseconds.clamp(0, 60000));
        if (duration >= 60000 && !busy) unawaited(stop());
      });
    } catch (e) {
      if (mounted) setState(() => error = audioError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stop() async {
    if (busy || !recording) return;
    timer?.cancel();
    watch.stop();
    setState(() {
      busy = true;
      duration = watch.elapsedMilliseconds.clamp(1, 60000);
    });
    try {
      final bytes = await voiceChannel.invokeMethod<Uint8List>('stop');
      if (bytes == null || bytes.isEmpty || duration < 700) {
        throw const FormatException(
          'That was a little short. Record for at least a second.',
        );
      }
      if (mounted) setState(() => draft = bytes);
    } catch (e) {
      if (mounted) setState(() => error = audioError(e));
    } finally {
      if (mounted) {
        setState(() {
          recording = false;
          busy = false;
        });
      }
    }
  }

  Future<void> send() async {
    if (draft == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await voiceChannel.invokeMethod<void>('stopPlayback', {
        'id': 'voice-draft',
      });
      await widget.onSend(draft!, duration);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = audioError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && recording) {
      timer?.cancel();
      watch.stop();
      unawaited(voiceChannel.invokeMethod<void>('cancel').catchError((_) {}));
      setState(() {
        recording = false;
        busy = false;
        error = 'Recording cancelled when the app left the foreground.';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    watch.stop();
    unawaited(voiceChannel.invokeMethod<void>('cancel').catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'A little more personal.',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w600,
              letterSpacing: -.6,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Record a voice message. Listen before you send.',
            style: TextStyle(color: muted, height: 1.5),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: accentSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: mint.withValues(alpha: .18)),
            ),
            child: draft != null
                ? VoiceNotePlayer(
                    id: 'voice-draft',
                    durationMs: duration,
                    load: () async => draft!,
                  )
                : Column(
                    children: [
                      Icon(
                        recording ? Icons.mic : Icons.mic_none_rounded,
                        color: mint,
                        size: 32,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        voiceTime(duration),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w300,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        recording
                            ? 'Recording · 60 second limit'
                            : 'Ready when you are · Up to 60 seconds',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  height: 1.4,
                ),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: busy
                ? null
                : draft != null
                ? send
                : recording
                ? stop
                : start,
            icon: Icon(
              draft != null
                  ? Icons.arrow_upward_rounded
                  : recording
                  ? Icons.stop_rounded
                  : Icons.mic_none_rounded,
            ),
            label: Text(
              busy
                  ? 'Please wait…'
                  : draft != null
                  ? 'Send voice message'
                  : recording
                  ? 'Stop recording'
                  : 'Start recording',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Discard'),
          ),
        ],
      ),
    ),
  );
}
