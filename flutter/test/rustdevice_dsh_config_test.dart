import 'package:flutter_hbb/utils/rustdevice_dsh_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hub URL can be derived from the configured ID or relay server host',
      () {
    expect(RustDeviceDshConfig.hubFromServer('192.168.1.10'),
        'http://192.168.1.10:21122');
    expect(RustDeviceDshConfig.hubFromServer('id.example.com:21116'),
        'http://id.example.com:21122');
    expect(RustDeviceDshConfig.hubFromServer('https://id.example.com:21116/'),
        'http://id.example.com:21122');
    expect(RustDeviceDshConfig.hubFromServer(''), '');
    expect(RustDeviceDshConfig.hostOf('relay.example.com:21117'),
        'relay.example.com');
  });

  test('configured hub URLs are normalized', () {
    expect(RustDeviceDshConfig.normalizeHub('192.168.1.10:21122/'),
        'http://192.168.1.10:21122');
    expect(RustDeviceDshConfig.normalizeHub('http://hub.local:21122/'),
        'http://hub.local:21122');
    expect(RustDeviceDshConfig.normalizeHub('  '), '');
    expect(RustDeviceDshConfig.normalizeHub('not a url'), '');
  });

  test('relay URI targets the device path and carries the hub token', () {
    final withToken = RustDeviceDshConfig.relayUri(
      hub: 'http://192.168.1.10:21122',
      token: 'secret',
      deviceId: '100100100',
    );
    expect(withToken.toString(),
        'http://192.168.1.10:21122/dsh/100100100/?token=secret');

    final noToken = RustDeviceDshConfig.relayUri(
      hub: 'http://192.168.1.10:21122/',
      token: '',
      deviceId: '100100100',
    );
    expect(noToken.toString(), 'http://192.168.1.10:21122/dsh/100100100/');

    final escaped = RustDeviceDshConfig.relayUri(
      hub: 'http://hub:21122',
      token: '',
      deviceId: 'a/b',
    );
    expect(escaped!.path, '/dsh/a%2Fb/');
    expect(
      RustDeviceDshConfig.relayUri(hub: '', token: '', deviceId: '1'),
      isNull,
    );
  });
}
