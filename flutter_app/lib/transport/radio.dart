import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import '../core/protocol.dart';

class RadioTransport {
  static const methods = MethodChannel('meshchat/radio');
  static const events = EventChannel('meshchat/radio-events');
  final void Function(String, Json) receive;
  final void Function(Json) event;
  StreamSubscription<dynamic>? subscription;
  final Set<String> links = {};
  RadioTransport(this.receive, this.event);
  void start() {
    subscription = events.receiveBroadcastStream().listen(
      (raw) {
        final e = Map<String, dynamic>.from(raw);
        if (e['type'] == 'data') {
          try {
            receive(
              'bt:${e['link']}',
              Map<String, dynamic>.from(jsonDecode(e['frame'])),
            );
          } catch (_) {
            event({'type': 'error', 'message': 'Invalid Bluetooth frame'});
          }
        } else {
          if (e['type'] == 'btConnected') links.add(e['link']);
          if (e['type'] == 'btDisconnected') links.remove(e['link']);
          event(e);
        }
      },
      onError: (_) => event({
        'type': 'error',
        'message': 'Radio unavailable on this device',
      }),
    );
  }

  Future<dynamic> call(String method, [Json args = const {}]) =>
      methods.invokeMethod(method, args);
  Future<void> send(Json p, {String? except}) async {
    for (final link in links.toList()) {
      if ('bt:$link' != except) {
        await call('btSend', {'link': link, 'frame': jsonEncode(p)});
      }
    }
  }

  Future<void> close() async {
    await subscription?.cancel();
    await call('stop');
  }
}
