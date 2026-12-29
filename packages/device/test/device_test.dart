import 'dart:typed_data';

import 'package:device/device.dart';
import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  test('device package links against protocol', () {
    expect(deviceVersion, '0.0.1');
    expect(protocolVersion, '0.0.1');
  });

  test('A7cProfile exposes the 139-row property table', () {
    expect(A7cProfile.profileId, 'a7c');
    expect(A7cProfile.modelName, 'ILCE-7C');
    expect(A7cProfile.propertyTableSize, 139);
    expect(A7cProfile.concretePropertyCount, 138);
    expect(A7cProfile.properties, hasLength(139));
    expect(A7cProfile.properties, same(devicePropertyTable));
    expect(
      A7cProfile.properties
          .where((row) => row.code != DevicePropCode.undefined),
      hasLength(138),
    );
  });

  test('A7cProfile.matches accepts only ILCE-7C DeviceInfo', () {
    expect(A7cProfile.matches(_deviceInfo()), isTrue);
    expect(
      A7cProfile.matches(_deviceInfo(model: 'ILCE-6400')),
      isFalse,
    );
    expect(A7cProfile.matches(null), isFalse);
  });

  test('CameraCapabilities probes properties and derives feature gates', () {
    final info = _sessionInfo(
      records: <DevicePropertyRecord>[
        const DevicePropertyRecord(
          code: DevicePropCode.liveViewStatus,
          dataType: PropertyDataType.uint16,
          getSet: PropertyGetSet.readWrite,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 1,
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.liveViewUrl,
          dataType: PropertyDataType.string,
          getSet: PropertyGetSet.read,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 'http://192.168.122.1/live',
          currentValue: 'http://192.168.122.1/live',
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.stillCaptureMode,
          dataType: PropertyDataType.uint16,
          getSet: PropertyGetSet.readWrite,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 0,
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.movieRecordingState,
          dataType: PropertyDataType.uint8,
          getSet: PropertyGetSet.read,
          isEnable: PropertyEnableStatus.displayOnly,
          defaultValue: 0,
          currentValue: 0,
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.contentsTransferEnableStatus,
          dataType: PropertyDataType.uint16,
          getSet: PropertyGetSet.read,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 1,
        ),
      ],
    );
    final capabilities = A7cProfile.capabilities(info);

    expect(capabilities.model, 'ILCE-7C');
    expect(capabilities.firmwareVersion, '2.03');
    expect(capabilities.operationCodes, contains(OperationCode.getDeviceInfo));
    expect(capabilities.supportsOperation(0x9209), isTrue);
    expect(capabilities.supportsOperation(0x9999), isFalse);
    expect(capabilities.supportsEvent(EventCode.sdieObjectPropChanged), isTrue);
    expect(capabilities.eventCodes, hasLength(1));

    expect(capabilities.propertyCount, 5);
    expect(capabilities.writablePropertyCount, 2);
    expect(capabilities.hasPropertyTable, isTrue);
    expect(
      capabilities.supportsProperty(DevicePropCode.batteryLevelIndicator),
      isFalse,
    );
    expect(
      capabilities.isPropertyWritable(DevicePropCode.stillCaptureMode),
      isTrue,
    );
    expect(
      capabilities.isPropertyWritable(DevicePropCode.movieRecordingState),
      isFalse,
    );
    expect(
      capabilities.property(DevicePropCode.liveViewUrl)?.currentString,
      'http://192.168.122.1/live',
    );

    expect(capabilities.supportsLiveView, isTrue);
    expect(capabilities.supportsStillCapture, isTrue);
    expect(capabilities.supportsMovieRecording, isTrue);
    expect(capabilities.supportsContentsTransfer, isTrue);
    expect(
      capabilities.missingTableProperties,
      hasLength(138 - 5),
    );
    expect(
      capabilities.missingTableProperties,
      isNot(contains(DevicePropCode.undefined)),
    );

    final json = capabilities.toJson();
    expect(json['propertyCount'], 5);
    expect(json['writablePropertyCount'], 2);
    expect(json['supportsLiveView'], isTrue);

    expect(
      A7cProfile.describe(capabilities),
      'ILCE-7C fw=2.03 ops=4 events=1 properties=5 (writable 2)',
    );
  });

  test('CameraCapabilities with no property table reports nothing supported',
      () {
    final capabilities = CameraCapabilities.fromSession(_sessionInfo());
    expect(capabilities.hasPropertyTable, isFalse);
    expect(capabilities.propertyCount, 0);
    expect(capabilities.supportsLiveView, isFalse);
    expect(capabilities.supportsStillCapture, isFalse);
    expect(capabilities.supportsMovieRecording, isFalse);
    expect(capabilities.supportsContentsTransfer, isFalse);
    expect(capabilities.missingTableProperties, hasLength(138));
    expect(
      A7cProfile.describe(capabilities),
      'ILCE-7C fw=2.03 ops=4 events=1 properties=0 (writable 0)',
    );
  });
}

DeviceInfo _deviceInfo({String model = 'ILCE-7C'}) => DeviceInfo(
      standardVersion: 0x0064,
      vendorExtensionId: 0x0000000B,
      vendorExtensionVersion: 0x0100,
      vendorExtensionDesc: 'Sony PTP Extension',
      functionalMode: 0,
      operationsSupported: const <int>[0x1001, 0x1002, 0x9201, 0x9209],
      eventsSupported: const <int>[0xC203],
      devicePropertiesSupported: const <int>[],
      captureFormats: const <int>[0x3801],
      imageFormats: const <int>[0x3801, 0xB101],
      manufacturer: 'Sony Corporation',
      model: model,
      deviceVersion: '2.03',
      serialNumber: '0000000',
    );

SessionInfo _sessionInfo({
  DeviceInfo? deviceInfo,
  List<DevicePropertyRecord> records = const <DevicePropertyRecord>[],
}) =>
    SessionInfo(
      ack: InitCommandAck(
        connectionNumber: 1,
        guid: Uint8List(16),
        friendlyName: 'ILCE-7C',
        protocolVersion: 0x00010000,
      ),
      extDeviceInfo: Uint8List(0),
      mode: SessionMode.ptp,
      deviceInfo: deviceInfo ?? _deviceInfo(),
      properties: DevicePropertySet(records),
    );
