import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera_platform/camera_platform.dart';

/// Where a candidate camera host came from.
enum DiscoverySource {
  /// Camera's well-known direct AP gateway (`192.168.122.1`).
  direct,

  /// Answered an SSDP M-SEARCH.
  ssdp,

  /// Entered by the user.
  manual,
}

/// A reachable camera endpoint on the local Wi-Fi link.
class DiscoveredCamera {
  const DiscoveredCamera({
    required this.host,
    required this.port,
    required this.source,
  });

  final String host;
  final int port;
  final DiscoverySource source;

  String get address => '$host:$port';

  @override
  String toString() => 'DiscoveredCamera($address, ${source.name})';
}

/// Injectable TCP prober: returns true when a PTP/IP endpoint answers.
typedef HostProber = Future<bool> Function(
  String host,
  int port,
  Duration timeout,
);

/// Injectable SSDP querier: returns candidate hosts from M-SEARCH replies.
typedef SsdpQuerier = Future<List<String>> Function(Duration timeout);

/// Default direct AP gateway for Sony cameras (A7C measured).
const String kDirectCameraHost = '192.168.122.1';
const int kDefaultPtpPort = 15740;

/// Discovers reachable PTP/IP camera endpoints.
///
/// Order: direct gateway first, then SSDP M-SEARCH answers. Hosts that accept
/// a TCP connection on [port] are returned in that order, de-duplicated.
/// Both [prober] and [ssdp] are injectable so widget/unit tests never touch
/// the network.
class CameraDiscovery {
  CameraDiscovery({
    this.port = kDefaultPtpPort,
    HostProber? prober,
    SsdpQuerier? ssdp,
    this.directHost = kDirectCameraHost,
  })  : prober = prober ?? tcpProbe,
        ssdp = ssdp ?? ssdpDiscover;

  final int port;
  final String directHost;
  final HostProber prober;
  final SsdpQuerier ssdp;

  /// Returns reachable endpoints; empty when the camera is not on this link.
  Future<List<DiscoveredCamera>> discover({
    Duration probeTimeout = const Duration(milliseconds: 700),
    Duration ssdpTimeout = const Duration(seconds: 2),
  }) async {
    final candidates = <String>[directHost];
    try {
      final fromSsdp = await ssdp(ssdpTimeout);
      for (final host in fromSsdp) {
        if (!candidates.contains(host)) candidates.add(host);
      }
    } catch (_) {
      // SSDP requires MulticastLock and may be unavailable; direct probe still runs.
    }

    final results = await Future.wait(
      candidates.map((host) async {
        final ok = await prober(host, port, probeTimeout);
        return ok
            ? DiscoveredCamera(
                host: host,
                port: port,
                source: host == directHost
                    ? DiscoverySource.direct
                    : DiscoverySource.ssdp,
              )
            : null;
      }),
    );
    return results.whereType<DiscoveredCamera>().toList(growable: false);
  }

  /// Plain TCP reachability check on a PTP/IP endpoint.
  static Future<bool> tcpProbe(
    String host,
    int port,
    Duration timeout,
  ) async {
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sends an SSDP M-SEARCH for Sony's UPnP description and extracts unique
  /// IPv4 hosts from `LOCATION` headers. Caller should hold MulticastLock.
  static Future<List<String>> ssdpDiscover(Duration timeout) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final hosts = <String>[];
    final completer = Completer<List<String>>();
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete(hosts);
    });

    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final response = utf8.decode(datagram.data, allowMalformed: true);
      final host = ssdpLocationHost(response);
      if (host != null && !hosts.contains(host)) hosts.add(host);
    }, onError: (_) {
      if (!completer.isCompleted) completer.complete(hosts);
    }, onDone: () {
      if (!completer.isCompleted) completer.complete(hosts);
    });

    final request = utf8.encode(
      'M-SEARCH * HTTP/1.1\r\n'
      'HOST: 239.255.255.250:1900\r\n'
      'MAN: "ssdp:discover"\r\n'
      'MX: 2\r\n'
      'ST: urn:schemas-sony-com:service:ScalarWebAPI:1\r\n'
      '\r\n',
    );
    try {
      socket.send(request, InternetAddress('239.255.255.250'), 1900);
    } catch (_) {
      timer.cancel();
      socket.close();
      return <String>[];
    }
    final found = await completer.future;
    timer.cancel();
    socket.close();
    return found;
  }

  /// Extracts the host from an SSDP `LOCATION` header (case-insensitive).
  static String? ssdpLocationHost(String response) {
    for (final line in const LineSplitter().convert(response)) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      if (line.substring(0, colon).trim().toLowerCase() != 'location') continue;
      final uri = Uri.tryParse(line.substring(colon + 1).trim());
      final host = uri?.host;
      if (host != null &&
          host.isNotEmpty &&
          InternetAddress.tryParse(host) != null) {
        return host;
      }
    }
    return null;
  }
}

/// Matches Sony's Wi-Fi Direct hotspot name: `DIRECT-<4 chars>:<model>`,
/// e.g. `DIRECT-auE1:ILCE-7C`.
final RegExp _sonyDirectSsid = RegExp(r'^DIRECT-[0-9A-Za-z]{2,8}[:：](.+)$');
final RegExp _sonyModelPrefix =
    RegExp(r'^(ILCE|ILCA|DSC|ZV|FX|NEX|SLT)', caseSensitive: false);

/// Whether [ssid] looks like a Sony camera direct hotspot.
///
/// Sony cameras create a Wi-Fi Direct group named `DIRECT-xxxx:<model>`
/// (A7C: `DIRECT-auE1:ILCE-7C`). Any `DIRECT-` name whose suffix starts with
/// a Sony model family is treated as a camera candidate; unrelated
/// `DIRECT-` devices (printers, TVs) are rejected.
bool isSonyCameraSsid(String ssid) {
  final trimmed = ssid.trim();
  final match = _sonyDirectSsid.firstMatch(trimmed);
  if (match == null) {
    // Hotspot/AP modes that expose the model name without the DIRECT- prefix.
    return trimmed.toUpperCase().contains('ILCE-7C');
  }
  final model = match.group(1)!.trim();
  if (_sonyModelPrefix.hasMatch(model)) return true;
  return model.toUpperCase().contains('ILCE-7C');
}

/// Filters [networks] to likely camera hotspots, best candidate first:
/// target model first, then stronger signal.
List<WifiNetworkInfo> rankCameraWifiNetworks(
  Iterable<WifiNetworkInfo> networks,
) {
  final candidates = networks.where((n) => isSonyCameraSsid(n.ssid)).toList();
  int score(WifiNetworkInfo n) {
    final target = n.ssid.toUpperCase().contains('ILCE-7C') ? 1 : 0;
    return target * 1000 + (n.rssi + 100).clamp(0, 100);
  }

  candidates.sort((a, b) => score(b).compareTo(score(a)));
  return candidates;
}
