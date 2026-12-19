import 'package:flutter_hbb/utils/rustdevice_agent_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('agent WebSocket URL uses ws(s), role, device and optional token', () {
    final withToken = RustDeviceAgentConfig.agentUri(
      hub: 'http://192.168.1.10:21122/',
      deviceId: '100100100',
      deviceName: 'Studio Mac',
      token: 'secret',
    )!;
    expect(withToken.scheme, 'ws');
    expect(withToken.host, '192.168.1.10');
    expect(withToken.port, 21122);
    expect(withToken.path, '/ws/agent');
    expect(withToken.queryParameters['device_id'], '100100100');
    expect(withToken.queryParameters['role'], 'client');
    expect(withToken.queryParameters['name'], 'Studio Mac');
    expect(withToken.queryParameters['token'], 'secret');

    final noToken = RustDeviceAgentConfig.agentUri(
      hub: 'https://hub.example.com',
      deviceId: 'a',
      deviceName: 'A',
      token: '',
    )!;
    expect(noToken.scheme, 'wss');
    expect(noToken.queryParameters.containsKey('token'), isFalse);
  });

  test('agent URL rejects missing hub or device id', () {
    expect(
      RustDeviceAgentConfig.agentUri(
        hub: '',
        deviceId: '1',
        deviceName: 'x',
        token: '',
      ),
      isNull,
    );
    expect(
      RustDeviceAgentConfig.agentUri(
        hub: 'http://hub:21122',
        deviceId: ' ',
        deviceName: 'x',
        token: '',
      ),
      isNull,
    );
  });

  test('mode names round-trip through the shared media bits', () {
    expect(RustDeviceAgentConfig.modeFromName('screen'), 1);
    expect(RustDeviceAgentConfig.modeFromName('audio'), 2);
    expect(RustDeviceAgentConfig.modeFromName('both'), 3);
    expect(RustDeviceAgentConfig.modeFromName('unexpected'), 3);
    expect(RustDeviceAgentConfig.modeName(1), 'screen');
    expect(RustDeviceAgentConfig.modeName(2), 'audio');
    expect(RustDeviceAgentConfig.modeName(3), 'both');
  });

  test('delegated control body asks the target to control the peer', () {
    final body = RustDeviceAgentConfig.controlRequest(
      fromDevice: 'current',
      targetDevice: 'target',
      peerId: 'controlled',
      mode: 2,
    );
    expect(body['fromDevice'], 'current');
    expect(body['targetDevice'], 'target');
    expect(body['peerId'], 'controlled');
    expect(body['mode'], 'audio');
  });
}
