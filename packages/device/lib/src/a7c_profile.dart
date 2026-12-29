import 'package:protocol/protocol.dart';

/// Capability snapshot derived from a ready [SessionInfo].
///
/// The profile never hard-codes what a camera can do: operation, event and
/// property support all come from the session's `GetDeviceInfo` and
/// `SDIO_GetAllExtDevicePropInfo` responses.
class CameraCapabilities {
  CameraCapabilities({
    Iterable<int> operations = const <int>[],
    Iterable<int> events = const <int>[],
    Iterable<DevicePropertyRecord> properties = const <DevicePropertyRecord>[],
    this.model,
    this.firmwareVersion,
  })  : operationCodes = Set<int>.unmodifiable(operations),
        eventCodes = Set<int>.unmodifiable(events),
        properties = Map<int, DevicePropertyRecord>.unmodifiable(<int,
            DevicePropertyRecord>{
          for (final property in properties) property.code: property,
        });

  factory CameraCapabilities.fromSession(SessionInfo info) {
    final deviceInfo = info.deviceInfo;
    return CameraCapabilities(
      operations: deviceInfo?.operationsSupported ?? const <int>[],
      events: deviceInfo?.eventsSupported ?? const <int>[],
      properties: info.properties.records,
      model: deviceInfo?.model,
      firmwareVersion: deviceInfo?.deviceVersion,
    );
  }

  final Set<int> operationCodes;
  final Set<int> eventCodes;

  /// Supported properties, keyed by `DevicePropCode`.
  final Map<int, DevicePropertyRecord> properties;

  final String? model;
  final String? firmwareVersion;

  int get propertyCount => properties.length;

  int get writablePropertyCount =>
      properties.values.where((property) => property.isWritable).length;

  bool get hasPropertyTable => properties.isNotEmpty;

  bool supportsOperation(int code) => operationCodes.contains(code);

  bool supportsEvent(int code) => eventCodes.contains(code);

  bool supportsProperty(int code) => properties.containsKey(code);

  bool isPropertyWritable(int code) => properties[code]?.isWritable ?? false;

  DevicePropertyRecord? property(int code) => properties[code];

  /// Concrete table entries (excluding the `0x0000` sentinel) not reported by
  /// the camera.
  Set<int> get missingTableProperties => Set<int>.unmodifiable(<int>{
        for (final descriptor in devicePropertyTable)
          if (descriptor.code != DevicePropCode.undefined &&
              !properties.containsKey(descriptor.code))
            descriptor.code,
      });

  /// V1 feature gates derived from probed properties.
  bool get supportsLiveView =>
      supportsProperty(DevicePropCode.liveViewStatus) &&
      supportsProperty(DevicePropCode.liveViewUrl);

  bool get supportsStillCapture =>
      supportsProperty(DevicePropCode.stillCaptureMode);

  bool get supportsMovieRecording =>
      supportsProperty(DevicePropCode.movieRecordingState);

  bool get supportsContentsTransfer =>
      supportsProperty(DevicePropCode.contentsTransferEnableStatus);

  Map<String, Object?> toJson() => <String, Object?>{
        'model': model,
        'firmwareVersion': firmwareVersion,
        'operationCount': operationCodes.length,
        'eventCount': eventCodes.length,
        'propertyCount': propertyCount,
        'writablePropertyCount': writablePropertyCount,
        'supportsLiveView': supportsLiveView,
        'supportsStillCapture': supportsStillCapture,
        'supportsMovieRecording': supportsMovieRecording,
        'supportsContentsTransfer': supportsContentsTransfer,
      };
}

/// Static profile for the V1 target camera: Sony ILCE-7C (A7C).
///
/// Provides the 139-entry property table and maps a live [SessionInfo] to a
/// [CameraCapabilities] snapshot.
abstract final class A7cProfile {
  static const String profileId = 'a7c';
  static const String modelName = 'ILCE-7C';
  static const String displayName = 'Sony ILCE-7C (A7C)';

  /// Rows in [properties], including the `0x0000` Undefined sentinel.
  static const int propertyTableSize = 139;

  /// Concrete property codes in the table (139 rows minus the sentinel).
  static const int concretePropertyCount = 138;

  static List<DevicePropertyDescriptor> get properties => devicePropertyTable;

  /// Whether [info] identifies an ILCE-7C.
  static bool matches(DeviceInfo? info) => info?.model == modelName;

  static CameraCapabilities capabilities(SessionInfo info) =>
      CameraCapabilities.fromSession(info);

  /// One-line capability summary for logs / diagnostics.
  static String describe(CameraCapabilities capabilities) {
    final buffer = StringBuffer()
      ..write(capabilities.model ?? 'unknown model')
      ..write(' fw=')
      ..write(capabilities.firmwareVersion ?? '?')
      ..write(' ops=')
      ..write(capabilities.operationCodes.length)
      ..write(' events=')
      ..write(capabilities.eventCodes.length)
      ..write(' properties=')
      ..write(capabilities.propertyCount)
      ..write(' (writable ')
      ..write(capabilities.writablePropertyCount)
      ..write(')');
    return buffer.toString();
  }
}
