import 'dart:async';

import 'package:cb_file_manager/services/torrent/torrent_clipboard_watcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final hashA = 'a' * 40;
  final hashB = 'b' * 40;
  final a = 'magnet:?xt=urn:btih:$hashA';
  final b = 'MAGNET:?xt=urn:btih:$hashB';
  const tick = Duration(milliseconds: 500);

  testWidgets('reads only new sequences, retries busy clipboard and stops', (
    tester,
  ) async {
    var sequence = 1;
    var reads = 0;
    final received = <String>[];
    final watcher = TorrentClipboardWatcher(
      sequence: () => sequence,
      readText: () async {
        reads++;
        if (reads == 1) throw PlatformException(code: 'busy');
        return 'text $a\n$a&dn=duplicate magnet:?xt=bad <$b>';
      },
      onMagnet: (link) async => received.add(link.hash),
    );
    await tester.pump(tick);
    watcher.start();
    await tester.pump(tick);
    expect(reads, 0);
    sequence++;
    await tester.pump(tick);
    expect(received, isEmpty);
    await tester.pump(tick);
    expect(received, [hashA, hashB]);
    await tester.pump(tick);
    watcher.stop();
    sequence++;
    await tester.pump(tick);
    expect(reads, 2);
  });

  testWidgets('without a sequence, skips old text on each enable', (
    tester,
  ) async {
    String? text = a;
    final received = <String>[];
    final watcher = TorrentClipboardWatcher(
      sequence: () => null,
      readText: () async => text,
      onMagnet: (link) async => received.add(link.hash),
    )..start();
    await tester.pump(tick);
    expect(received, isEmpty);
    text = null;
    await tester.pump(tick);
    text = 'https://example.org/test.torrent magnet:?xt=urn:btih:bad';
    await tester.pump(tick);
    text = b;
    await tester.pump(tick);
    await tester.pump(tick);
    watcher.stop();
    text = a;
    watcher.start();
    await tester.pump(tick);
    watcher.stop();
    expect(received, [hashB]);
  });

  testWidgets('disabling discards pending clipboard reads and queued links', (
    tester,
  ) async {
    var sequence = 1;
    final reading = Completer<String?>();
    final importing = Completer<void>();
    final received = <String>[];
    final watcher = TorrentClipboardWatcher(
      sequence: () => sequence,
      readText: () => reading.future,
      onMagnet: (link) async {
        received.add(link.hash);
        await importing.future;
      },
    )..start();
    sequence++;
    await tester.pump(tick);
    watcher.stop();
    reading.complete('$a\n$b');
    await tester.pump();
    expect(received, isEmpty);
    watcher.start();
    sequence++;
    await tester.pump(tick);
    watcher.stop();
    importing.complete();
    await tester.pump();
    expect(received, [hashA]);
  });
}
