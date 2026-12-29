import 'dart:typed_data';

import 'packets.dart';

/// Standard PTP `DeviceInfo` dataset (returned by `GetDeviceInfo 0x1001`).
///
/// Layout (ISO 15740, little-endian):
/// `u16 standardVersion + u32 vendorExtensionId + u16 vendorExtensionVersion
///  + PTPString vendorExtensionDesc + u16 functionalMode
///  + AUInt16 operationsSupported + AUInt16 eventsSupported
///  + AUInt16 devicePropertiesSupported + AUInt16 captureFormats
///  + AUInt16 imageFormats + PTPString manufacturer + PTPString model
///  + PTPString deviceVersion + PTPString serialNumber`
/// where `AUInt16` is a `u32` count followed by 16-bit values and `PTPString`
/// is a `u8` unit count (including a trailing NUL, 0 = empty) followed by
/// UTF-16LE units.
class DeviceInfo {
  const DeviceInfo({
    required this.standardVersion,
    required this.vendorExtensionId,
    required this.vendorExtensionVersion,
    required this.vendorExtensionDesc,
    required this.functionalMode,
    required this.operationsSupported,
    required this.eventsSupported,
    required this.devicePropertiesSupported,
    required this.captureFormats,
    required this.imageFormats,
    required this.manufacturer,
    required this.model,
    required this.deviceVersion,
    required this.serialNumber,
  });

  final int standardVersion;
  final int vendorExtensionId;
  final int vendorExtensionVersion;
  final String vendorExtensionDesc;
  final int functionalMode;
  final List<int> operationsSupported;
  final List<int> eventsSupported;
  final List<int> devicePropertiesSupported;
  final List<int> captureFormats;
  final List<int> imageFormats;
  final String manufacturer;
  final String model;
  final String deviceVersion;
  final String serialNumber;

  /// Decodes the dataset. Trailing bytes beyond the standard fields are
  /// ignored (some firmwares append extension data).
  static DeviceInfo decode(Uint8List payload) {
    final r = ByteReader(payload);
    final standardVersion = r.u16('standard version');
    final vendorExtensionId = r.u32('vendor extension id');
    final vendorExtensionVersion = r.u16('vendor extension version');
    final vendorExtensionDesc = r.ptpString('vendor extension desc');
    final functionalMode = r.u16('functional mode');
    final operationsSupported = r.u16Array('operations supported');
    final eventsSupported = r.u16Array('events supported');
    final devicePropertiesSupported = r.u16Array('device properties supported');
    final captureFormats = r.u16Array('capture formats');
    final imageFormats = r.u16Array('image formats');
    final manufacturer = r.ptpString('manufacturer');
    final model = r.ptpString('model');
    final deviceVersion = r.ptpString('device version');
    final serialNumber = r.ptpString('serial number');
    return DeviceInfo(
      standardVersion: standardVersion,
      vendorExtensionId: vendorExtensionId,
      vendorExtensionVersion: vendorExtensionVersion,
      vendorExtensionDesc: vendorExtensionDesc,
      functionalMode: functionalMode,
      operationsSupported: List<int>.unmodifiable(operationsSupported),
      eventsSupported: List<int>.unmodifiable(eventsSupported),
      devicePropertiesSupported:
          List<int>.unmodifiable(devicePropertiesSupported),
      captureFormats: List<int>.unmodifiable(captureFormats),
      imageFormats: List<int>.unmodifiable(imageFormats),
      manufacturer: manufacturer,
      model: model,
      deviceVersion: deviceVersion,
      serialNumber: serialNumber,
    );
  }

  Uint8List encode() {
    final w = ByteWriter()
      ..u16(standardVersion)
      ..u32(vendorExtensionId)
      ..u16(vendorExtensionVersion)
      ..ptpString(vendorExtensionDesc)
      ..u16(functionalMode)
      ..u16Array(operationsSupported)
      ..u16Array(eventsSupported)
      ..u16Array(devicePropertiesSupported)
      ..u16Array(captureFormats)
      ..u16Array(imageFormats)
      ..ptpString(manufacturer)
      ..ptpString(model)
      ..ptpString(deviceVersion)
      ..ptpString(serialNumber);
    return w.toBytes();
  }
}
