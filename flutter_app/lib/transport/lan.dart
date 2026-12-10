import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../core/protocol.dart';

class LanTransport {
  final void Function(String link, Json packet) receive;
  final void Function() changed;
  final void Function(String) error;
  final Map<String, WebSocket> links = {};
  HttpServer? server;
  RawDatagramSocket? discovery;
  bool connecting = false;
  bool get hosting => server != null;
  LanTransport(this.receive, this.changed, this.error);
  void attach(WebSocket ws, String id) {
    ws.pingInterval = const Duration(seconds: 15);
    links[id] = ws;
    changed();
    var count = 0;
    var window = DateTime.now();
    ws.listen(
      (frame) {
        if (DateTime.now().difference(window).inSeconds >= 1) {
          count = 0;
          window = DateTime.now();
        }
        if (++count > 100 || frame is! String || frame.length > maxFrame) {
          ws.close(1009);
          return;
        }
        try {
          receive(id, Map<String, dynamic>.from(jsonDecode(frame)));
        } catch (_) {
          error('Malformed network frame rejected');
        }
      },
      onDone: () {
        links.remove(id);
        changed();
      },
      onError: (_) {
        links.remove(id);
        changed();
        error('Connection interrupted. Check local Wi-Fi and reconnect.');
      },
    );
  }

  Future<int> host({int port = 3000, bool discoverable = true}) async {
    if (server != null) return server!.port;
    server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    server!.listen((request) async {
      if (request.uri.path == '/ws' &&
          WebSocketTransformer.isUpgradeRequest(request) &&
          links.length < 16) {
        try {
          attach(await WebSocketTransformer.upgrade(request), randomId());
        } catch (_) {
          error('Unable to accept connection');
        }
      } else {
        request.response.statusCode = 404;
        await request.response.close();
      }
    });
    if (discoverable) {
      try {
        discovery = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          45454,
        );
        discovery!.listen((event) {
          if (event != RawSocketEvent.read) return;
          final d = discovery?.receive();
          if (d != null &&
              d.data.length < 100 &&
              utf8.decode(d.data, allowMalformed: true) ==
                  'MESHCHAT_DISCOVER') {
            discovery?.send(
              utf8.encode('MESHCHAT_RELAY:${server!.port}'),
              d.address,
              d.port,
            );
          }
        });
      } catch (_) {
        error('Relay started. UDP discovery unavailable; use manual address.');
      }
    }
    changed();
    return server!.port;
  }

  static bool localAddress(String host) {
    final a = InternetAddress.tryParse(host);
    if (a == null || a.type != InternetAddressType.IPv4) return false;
    final b = a.rawAddress;
    return b[0] == 10 ||
        b[0] == 127 ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 169 && b[1] == 254);
  }

  Future<void> connect(String host, int port) async {
    if (!localAddress(host) || port < 1 || port > 65535) {
      throw const FormatException(
        'Enter a private local IPv4 address and port 1–65535',
      );
    }
    connecting = true;
    changed();
    try {
      attach(
        await WebSocket.connect(
          'ws://$host:$port/ws',
        ).timeout(const Duration(seconds: 8)),
        '$host:$port',
      );
    } finally {
      connecting = false;
      changed();
    }
  }

  void send(Json p, {String? except}) {
    final frame = jsonEncode(p);
    for (final e in links.entries.toList()) {
      if (e.key != except) {
        try {
          e.value.add(frame);
        } catch (_) {
          error('Link unavailable; valid messages will retry');
        }
      }
    }
  }

  Future<void> stop() async {
    discovery?.close();
    discovery = null;
    for (final ws in links.values.toList()) {
      unawaited(ws.close());
    }
    links.clear();
    await server?.close(force: true);
    server = null;
    changed();
  }

  Future<List<String>> discover() async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final found = <String>{};
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final d = socket.receive();
      if (d == null ||
          d.data.length > 100 ||
          !localAddress(d.address.address)) {
        return;
      }
      final response = utf8.decode(d.data, allowMalformed: true);
      final m = RegExp(r'^MESHCHAT_RELAY:(\d{1,5})$').firstMatch(response);
      final port = int.tryParse(m?.group(1) ?? '');
      if (port != null && port > 0 && port <= 65535) {
        found.add('${d.address.address}:$port');
      }
    });
    try {
      for (var i = 0; i < 3; i++) {
        socket.send(
          utf8.encode('MESHCHAT_DISCOVER'),
          InternetAddress('255.255.255.255'),
          45454,
        );
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } finally {
      socket.close();
    }
    return found.toList();
  }
}
