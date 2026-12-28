import 'package:protocol/protocol.dart';
import 'package:protocol_replay/protocol_replay.dart';
import 'package:test/test.dart';

void main() {
  test('replay package links against protocol', () {
    expect(protocolReplayVersion, '0.0.1');
    expect(protocolVersion, '0.0.1');
  });
}
