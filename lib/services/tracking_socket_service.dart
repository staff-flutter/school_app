// Live Bus Location Tracking — shared Socket.IO connection.


import 'dart:async';
import 'dart:convert';
import 'dart:io' as dart_io;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/constants/live_tracking_constants.dart';
import 'package:school_app/services/api_service.dart';

class TrackingSocketService extends GetxService {
  static TrackingSocketService get to {
    if (!Get.isRegistered<TrackingSocketService>()) {
      Get.put(TrackingSocketService(), permanent: true);
    }
    return Get.find<TrackingSocketService>();
  }

  io.Socket? _socket;
  final isConnected = false.obs;

  final _updates = StreamController<Map<String, dynamic>>.broadcast();

  /// location:update events from the server (for the live map).
  Stream<Map<String, dynamic>> get locationUpdates => _updates.stream;

  /// Bus rooms we want to be in. Re-joined after every reconnect, because
  /// the server forgets a socket's rooms when it disconnects.
  final Set<String> _joinedBuses = {};

  /// Pings waiting to be sent while the socket is offline (bounded).
  final List<Map<String, dynamic>> _queue = [];

  /// scheme://host:port with the port ALWAYS present.
  String _socketUrl() {
    final u = Uri.parse(ApiConstants.baseUrl);
    final port = (u.hasPort && u.port != 0)
        ? u.port
        : (u.scheme == 'https' ? 443 : 80);
    return '${u.scheme}://${u.host}:$port';
  }

  void ensureConnected() {
    if (_socket != null) {
      if (!_socket!.connected) _socket!.connect();
      return;
    }

    final token = Get.find<ApiService>().getToken();
    final url = _socketUrl();
    // If this line shows ":443" in the console, the fixed code is running.
    debugPrint('[SOCKET] connecting to $url');
    // if (kDebugMode) _debugProbe(url, '$token'); // enable only to debug nginx

    _socket = io.io(
      url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .setExtraHeaders({
        'Authorization': 'Bearer $token',
        'Cookie': 'token=$token',
      })
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );

    _socket!
      ..onConnect((_) {
        debugPrint('[SOCKET] connected id=${_socket?.id}');
        isConnected.value = true;
        for (final b in _joinedBuses) {
          _socket!.emit(LiveTrackingConstants.evJoin, 'bus:$b');
        }
        _flushQueue();
      })
      ..onDisconnect((reason) {
        debugPrint('[SOCKET] disconnected: $reason');
        isConnected.value = false;
      })
      ..onConnectError((e) {
        debugPrint('[SOCKET] connect error: $e');
        isConnected.value = false;
      })
      ..onAny((event, data) => debugPrint('[SOCKET] event=$event data=$data'))
      ..on(LiveTrackingConstants.evUpdate, (data) {
        if (data is Map) _updates.add(Map<String, dynamic>.from(data));
      });

    _socket!.connect();
  }


  /// TEMPORARY diagnostics: shows the real HTTP answer of the server, which
  /// the library hides behind "was not upgraded to websocket". Remove later.
  Future<void> _debugProbe(String base, String token) async {
    Future<void> hit(String label, String query, {required bool upgrade}) async {
      final client = dart_io.HttpClient();
      try {
        final req = await client.getUrl(Uri.parse('$base/socket.io/?$query'));
        if (upgrade) {
          final key = base64.encode(
              List<int>.generate(16, (_) => Random().nextInt(256)));
          req.headers
            ..set('Connection', 'Upgrade')
            ..set('Upgrade', 'websocket')
            ..set('Sec-WebSocket-Version', '13')
            ..set('Sec-WebSocket-Key', key);
        }
        req.headers
          ..set('Authorization', 'Bearer $token')
          ..set('Cookie', 'token=$token');
        final res = await req.close().timeout(const Duration(seconds: 10));
        final h = res.headers;
        debugPrint('[PROBE] $label -> ${res.statusCode} ${res.reasonPhrase} '
            'server=${h.value('server')} content-type=${h.value('content-type')} '
            'cf-ray=${h.value('cf-ray')} via=${h.value('via')}');
        if (res.statusCode != 101) {
          final body = await res
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 5), onTimeout: () => '');
          debugPrint('[PROBE] $label body: '
              '${body.length > 200 ? body.substring(0, 200) : body}');
        }
      } catch (e) {
        debugPrint('[PROBE] $label error: $e');
      } finally {
        client.close(force: true);
      }
    }

    await hit('polling', 'EIO=4&transport=polling', upgrade: false);
    await hit('websocket-upgrade', 'EIO=4&transport=websocket', upgrade: true);
  }

  /// Sends a ping now, or holds it (bounded) until the socket reconnects.
  void emitPing(Map<String, dynamic> ping) {
    debugPrint('[SOCKET] emit location:ping connected=${_socket?.connected} $ping');
    if (_socket?.connected == true) {
      _socket!.emit(LiveTrackingConstants.evPing, ping);
    } else {
      _queue.add(ping);
      if (_queue.length > LiveTrackingConstants.maxQueuedPings) {
        _queue.removeAt(0); // drop the oldest
      }
      ensureConnected();
    }
  }

  /// Parent side: receive updates of ONE bus (server room "bus:<busId>").
  void joinBusRoom(String busId) {
    _joinedBuses.add(busId);
    ensureConnected();
    if (_socket?.connected == true) {
      _socket!.emit(LiveTrackingConstants.evJoin, 'bus:$busId');
      debugPrint('[SOCKET] joined room bus:$busId');
    }
  }

  void leaveBusRoom(String busId) {
    _joinedBuses.remove(busId);
    if (_socket?.connected == true) {
      _socket!.emit(LiveTrackingConstants.evLeave, 'bus:$busId');
      debugPrint('[SOCKET] left room bus:$busId');
    }
  }

  /// Drops queued pings for a trip (called when the trip ends).
  void clearQueue() => _queue.clear();

  void _flushQueue() {
    while (_queue.isNotEmpty && _socket?.connected == true) {
      _socket!.emit(LiveTrackingConstants.evPing, _queue.removeAt(0));
    }
  }

  @override
  void onClose() {
    _updates.close();
    _socket?.dispose();
    super.onClose();
  }
}