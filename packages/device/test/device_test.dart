import 'package:device/device.dart';
import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  test('device package links against protocol', () {
    expect(deviceVersion, '0.0.1');
    expect(protocolVersion, '0.0.1');
  });
}
