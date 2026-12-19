// Manual smoke client for the 21122 hub's delegated control leg.
//
//   dart run tool/rustdevice_agent_smoke.dart http://127.0.0.1:21122 <hub-token> <device-id> <peer-id>
//
// It registers as role=client using the same URL/mode helpers as RustDeviceAgent, waits for a
// control_request and reports control_result. Pair it with a POST /api/control from another shell.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_hbb/utils/rustdevice_agent_config.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

Future<void> main(List<String> args) async {
  final hub = args.isNotEmpty ? args[0] : 'http://127.0.0.1:21122';
  final token = args.length > 1 ? args[1] : '';
  final deviceId = args.length > 2 ? args[2] : 'smoke-target';
  final peerId = args.length > 3 ? args[3] : 'peer-to-control';
  final uri = RustDeviceAgentConfig.agentUri(
    hub: hub,
    deviceId: deviceId,
    deviceName: 'RustDevice agent smoke',
    token: token,
  );
  if (uri == null) {
    stderr.writeln('invalid hub/device id');
    exit(2);
  }
  final channel = WebSocketChannel.connect(uri);
  await channel.ready.timeout(const Duration(seconds: 8));
  stdout.writeln('agent connected: $uri');
  late StreamSubscription subscription;
  final done = Completer<void>();
  subscription = channel.stream.listen((raw) {
    if (raw is! String) return;
    final message = jsonDecode(raw) as Map<String, dynamic>;
    stdout.writeln('received: ${message['type']}');
    if (message['type'] == 'control_request') {
      final requestId = message['requestId'] as String;
      final mode = RustDeviceAgentConfig.modeFromName(message['mode']);
      final reply = {
        'type': 'control_result',
        'requestId': requestId,
        'status': message['peerId'] == peerId ? 'started' : 'failed',
        'fromDevice': message['fromDevice'],
        'targetDevice': message['targetDevice'],
        'peerId': message['peerId'],
        'mode': RustDeviceAgentConfig.modeName(mode),
      };
      channel.sink.add(jsonEncode(reply));
      stdout.writeln('replied: ${jsonEncode(reply)}');
      if (!done.isCompleted) done.complete();
    }
  }, onDone: () {
    if (!done.isCompleted) done.complete();
  });
  await done.future.timeout(const Duration(seconds: 20), onTimeout: () {
    stderr.writeln('timed out waiting for control_request');
    exit(3);
  });
  await subscription.cancel();
  await channel.sink.close();
  stdout.writeln('agent smoke ok');
  exit(0);
}
