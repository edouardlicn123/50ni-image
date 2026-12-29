import 'package:fifty_ni_image/services/camera_discovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CameraDiscovery', () {
    test('direct gateway first, then SSDP hosts, de-duplicated', () async {
      final discovery = CameraDiscovery(
        prober: (host, port, timeout) async =>
            host == kDirectCameraHost || host == '192.168.1.42',
        ssdp: (_) async => <String>['192.168.1.42', kDirectCameraHost, '10.0.0.7'],
      );

      final found = await discovery.discover();

      expect(
        found.map((c) => c.address),
        <String>['$kDirectCameraHost:$kDefaultPtpPort', '192.168.1.42:$kDefaultPtpPort'],
      );
      expect(found.map((c) => c.source), <DiscoverySource>[
        DiscoverySource.direct,
        DiscoverySource.ssdp,
      ]);
    });

    test('SSDP failure does not block direct gateway probe', () async {
      final discovery = CameraDiscovery(
        prober: (host, port, timeout) async => host == kDirectCameraHost,
        ssdp: (_) => throw const SocketExceptionLike('no multicast'),
      );

      final found = await discovery.discover();

      expect(found.length, 1);
      expect(found.single.host, kDirectCameraHost);
    });

    test('nothing reachable returns empty list', () async {
      final discovery = CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      );
      expect(await discovery.discover(), isEmpty);
    });

    test('_locationHost parses LOCATION header case-insensitively', () {
      final response = <String>[
        'HTTP/1.1 200 OK',
        'location: HTTP://192.168.122.1:64321/dd.xml',
        'USN: uuid:sony',
      ].join('\r\n');
      expect(CameraDiscovery.ssdpLocationHost(response), '192.168.122.1');
      expect(CameraDiscovery.ssdpLocationHost('HTTP/1.1 200 OK'), isNull);
      expect(
        CameraDiscovery.ssdpLocationHost('LOCATION: http://example.com/dd.xml'),
        isNull,
      );
    });
  });
}

class SocketExceptionLike implements Exception {
  const SocketExceptionLike(this.message);
  final String message;
}
