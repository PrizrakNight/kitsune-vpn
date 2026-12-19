import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/models/install_event.dart';
import 'package:kitsune/src/models/server_message.dart';

void main() {
  group('InstallEvent.parse', () {
    test('ignores plain output', () {
      expect(InstallEvent.parse('Installing packages...'), isNull);
      expect(InstallEvent.parse('@@KITSUNE not json'), isNull);
    });

    test('reads a started step', () {
      final event = InstallEvent.parse(
        '@@KITSUNE {"e":"step","i":2,"n":11,"id":"step_packages","title":"Packages","skippable":false}',
      );
      expect(event, isA<StepStarted>().having((e) => e.id, 'id', 'step_packages').having((e) => e.total, 'total', 11));
    });

    test('reads a failure with its error note and log', () {
      final event = InstallEvent.parse(
        '@@KITSUNE {"e":"fail","i":8,"id":"step_hysteria","code":1,"skippable":true,'
        '"notes":[{"level":"error","code":"hy_start_failed","text":"Hysteria did not start","args":{}}],'
        '"log":["line 1","line 2"]}',
      );
      expect(event, isA<StepFailed>());
      final failure = event! as StepFailed;
      expect(failure.skippable, isTrue);
      expect(failure.error?.code, 'hy_start_failed');
      expect(failure.error?.level, MessageLevel.error);
      expect(failure.log, ['line 1', 'line 2']);
    });

    test('reads the final events', () {
      expect(InstallEvent.parse('@@KITSUNE {"e":"result","summary":{"server_ip":"1.2.3.4"}}'), isA<InstallResult>());
      expect(InstallEvent.parse('@@KITSUNE {"e":"done"}'), isA<InstallFinished>());
    });
  });
}
