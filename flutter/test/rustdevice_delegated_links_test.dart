import 'package:flutter_hbb/utils/rustdevice_delegated_links.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> notification({
  required String requestId,
  required String status,
  String peerId = 'source',
  String targetDevice = 'target',
  String mode = 'both',
}) {
  return {
    'type': 'delegated_session',
    'requestId': requestId,
    'status': status,
    'peerId': peerId,
    'targetDevice': targetDevice,
    'fromDevice': 'coordinator',
    'mode': mode,
  };
}

void main() {
  test('started draws a link and ended removes it', () {
    final book = RustDeviceDelegatedLinks();
    book.noteControlAccepted(
      requestId: 'r1',
      sourceId: 'source',
      targetId: 'target',
      mode: 3,
    );
    expect(book.links, hasLength(1));
    expect(book.links.single.fromId, 'source');
    expect(book.links.single.toId, 'target');

    final changed = book.handleHubNotification(notification(
      requestId: 'r1',
      status: 'ended',
    ));
    expect(changed, isTrue);
    expect(book.isEmpty, isTrue);
  });

  test(
      'failure arriving before the HTTP response suppresses the optimistic link',
      () {
    final book = RustDeviceDelegatedLinks();
    // Notification beats the POST response: request id is not mapped yet.
    book.handleHubNotification(notification(
      requestId: 'r1',
      status: 'failed',
    ));
    final added = book.noteControlAccepted(
      requestId: 'r1',
      sourceId: 'source',
      targetId: 'target',
      mode: 3,
    );
    expect(added, isFalse);
    expect(book.isEmpty, isTrue);

    // A later request for the same pair must work again.
    final later = book.noteControlAccepted(
      requestId: 'r2',
      sourceId: 'source',
      targetId: 'target',
      mode: 3,
    );
    expect(later, isTrue);
    expect(book.links, hasLength(1));
  });

  test('failure after a started notification removes the link', () {
    final book = RustDeviceDelegatedLinks();
    book.noteControlAccepted(
      requestId: 'r1',
      sourceId: 'source',
      targetId: 'target',
      mode: 3,
    );
    expect(
      book.handleHubNotification(notification(
        requestId: 'r1',
        status: 'unsupported',
      )),
      isTrue,
    );
    expect(book.isEmpty, isTrue);
  });

  test('started notification after reconnect restores a missing link', () {
    final book = RustDeviceDelegatedLinks();
    expect(
      book.handleHubNotification(notification(
        requestId: 'r9',
        status: 'started',
        peerId: 'peer',
        targetDevice: 'host',
        mode: 'screen',
      )),
      isTrue,
    );
    expect(book.links.single.fromId, 'peer');
    expect(book.links.single.toId, 'host');
    expect(book.links.single.mode, 1);
  });

  test('late started from a restore snapshot does not revive an ended request',
      () {
    final book = RustDeviceDelegatedLinks();
    book.handleHubNotification(notification(
      requestId: 'r-ended',
      status: 'ended',
      peerId: 'old-peer',
      targetDevice: 'old-target',
    ));
    // A restore fetch that started before the end notification arrives late.
    expect(
      book.handleHubNotification(notification(
        requestId: 'r-ended',
        status: 'started',
        peerId: 'old-peer',
        targetDevice: 'old-target',
      )),
      isFalse,
    );
    expect(book.isEmpty, isTrue);
  });

  test('a closed request cannot be re-added by a late control HTTP response',
      () {
    final book = RustDeviceDelegatedLinks();
    book.handleHubNotification(notification(
      requestId: 'r-failed',
      status: 'failed',
    ));
    expect(
      book.noteControlAccepted(
        requestId: 'r-failed',
        sourceId: 'source',
        targetId: 'target',
        mode: 3,
      ),
      isFalse,
    );
    expect(book.isEmpty, isTrue);
  });

  test('restoreFromSessions rebuilds only this coordinator active sessions',
      () {
    final book = RustDeviceDelegatedLinks();
    final changed = book.restoreFromSessions([
      {
        'requestId': 'r-restore',
        'fromDevice': 'coordinator',
        'targetDevice': 'target',
        'peerId': 'peer',
        'mode': 'screen',
      },
      {
        'requestId': 'r-other-coordinator',
        'fromDevice': 'other',
        'targetDevice': 'target2',
        'peerId': 'peer2',
        'mode': 'audio',
      },
    ], fromDevice: 'coordinator');
    expect(changed, isTrue);
    expect(book.links, hasLength(1));
    expect(book.links.single.fromId, 'peer');
    expect(book.links.single.toId, 'target');
    expect(book.links.single.mode, 1);

    // A second restore is idempotent.
    expect(
      book.restoreFromSessions([
        {
          'requestId': 'r-restore',
          'fromDevice': 'coordinator',
          'targetDevice': 'target',
          'peerId': 'peer',
          'mode': 'screen',
        },
      ], fromDevice: 'coordinator'),
      isFalse,
    );
  });

  test('restore snapshot ignores requests already ended locally', () {
    final book = RustDeviceDelegatedLinks();
    book.handleHubNotification(notification(
      requestId: 'r-done',
      status: 'ended',
      peerId: 'peer',
      targetDevice: 'target',
    ));
    final changed = book.restoreFromSessions([
      {
        'requestId': 'r-done',
        'fromDevice': 'coordinator',
        'targetDevice': 'target',
        'peerId': 'peer',
        'mode': 'both',
      },
    ], fromDevice: 'coordinator');
    expect(changed, isFalse);
    expect(book.isEmpty, isTrue);
  });

  test(
      'removing a source channel prunes only that channel and clears when empty',
      () {
    final book = RustDeviceDelegatedLinks();
    book.noteControlAccepted(
      requestId: 'r1',
      sourceId: 'source',
      targetId: 'target',
      mode: 3,
    );
    expect(book.removeSourceChannel('source', 1), isTrue);
    expect(book.links.single.mode, 2);
    expect(book.removeSourceChannel('source', 2), isTrue);
    expect(book.isEmpty, isTrue);
    expect(book.removeSourceChannel('source', 1), isFalse);
  });
}
