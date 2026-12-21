import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/play_updates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(PlayUpdates.channel, null));
  for (final scenario in <String, Map<String, dynamic>>{
    'minor': {'priority': 3, 'flexible': true, 'immediate': true},
    'major': {'priority': 4, 'immediate': true, 'flexible': true},
    'critical': {'priority': 5, 'immediate': true},
    'fallback': {'priority': 5, 'flexible': true},
    'resume': {'resume': true, 'immediate': true},
    'download': {'pending': true},
    'unsupported': {'priority': 0, 'immediate': true},
    'offline': {},
    'current': {},
  }.entries) {
    test('Play ${scenario.key}', () async {
      final calls = <String>[];
      final finish = Completer<void>();
      messenger.setMockMethodCallHandler(PlayUpdates.channel, (call) async {
        calls.add(call.method);
        if (scenario.key == 'offline') {
          throw PlatformException(code: 'offline');
        }
        if (call.method == 'check') {
          return scenario.value;
        }
        expect(call.arguments, true);
        await finish.future;
        return null;
      });
      var ads = false;
      final session = PlayUpdates.check(true).then((_) => ads = true);
      await Future<void>.delayed(Duration.zero);
      const modes = {
        'minor': 'flexible',
        'major': 'immediate',
        'critical': 'immediate',
        'fallback': 'flexible',
        'resume': 'immediate',
        'download': 'pending',
      };
      final mode = modes[scenario.key];
      expect(calls, ['check', if (mode != null) mode]);
      if (mode != null) {
        expect(ads, isFalse);
      }
      finish.complete();
      await session;
      expect(ads, isTrue);
    });
  }
  testWidgets('late check cannot launch a flow', (tester) async {
    final lateReply = Completer<dynamic>();
    messenger.setMockMethodCallHandler(PlayUpdates.channel, (call) {
      expect(call.method, 'check');
      return lateReply.future;
    });
    final check = PlayUpdates.check(false);
    await tester.pump(const Duration(seconds: 6));
    await check;
    lateReply.complete({'flexible': true});
    await tester.pump();
  });
}
