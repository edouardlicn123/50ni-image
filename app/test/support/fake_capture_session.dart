import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fifty_ni_image/data/live_view_controller.dart';
import 'package:protocol/protocol.dart';

/// A real, decodable 16x16 JPEG so `Image.memory` works in widget tests.
final Uint8List kTestJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABALDA4MChAODQ4SERATGCgaGBYWGDEjJR0oOjM9PDkzODdASFxOQERXRTc4UG1RV19iZ2hnPk1xeXBkeFxlZ2P/2wBDARESEhgVGC8aGi9jQjhCY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2P/wAARCAAQABADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDGoooriPQP/9k=',
);

/// Wraps [jpeg] in a 16-byte Sony live view header (`u32 offset + u32 size`).
Uint8List sonyFrame(Uint8List jpeg) {
  final out = Uint8List(16 + jpeg.length);
  final bd = ByteData.sublistView(out);
  bd.setUint32(0, 16, Endian.little);
  bd.setUint32(4, jpeg.length, Endian.little);
  out.setRange(16, 16 + jpeg.length, jpeg);
  return out;
}

DevicePropertyRecord intProp(int code, int value) => DevicePropertyRecord(
      code: code,
      dataType: PropertyDataType.int32,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.enabled,
      defaultValue: 0,
      currentValue: value,
    );

/// Writable enumeration property (e.g. f-number / shutter speed).
DevicePropertyRecord enumProp(
  int code, {
  required List<int> values,
  required int current,
  bool writable = true,
}) =>
    DevicePropertyRecord(
      code: code,
      dataType: PropertyDataType.uint16,
      getSet: writable ? PropertyGetSet.readWrite : PropertyGetSet.read,
      isEnable: writable
          ? PropertyEnableStatus.enabled
          : PropertyEnableStatus.displayOnly,
      defaultValue: values.first,
      currentValue: current,
      formFlag: PropertyFormFlag.enumeration,
      form: PropertyEnumeration(setValues: values, getSetValues: values),
    );

/// Range property with the given bounds (e.g. `0xD21D` 0..2).
DevicePropertyRecord rangeProp(
  int code, {
  required int min,
  required int max,
  required int current,
  PropertyDataType dataType = PropertyDataType.uint16,
  PropertyGetSet getSet = PropertyGetSet.read,
  PropertyEnableStatus isEnable = PropertyEnableStatus.displayOnly,
  int step = 1,
}) =>
    DevicePropertyRecord(
      code: code,
      dataType: dataType,
      getSet: getSet,
      isEnable: isEnable,
      defaultValue: min,
      currentValue: current,
      formFlag: PropertyFormFlag.range,
      form: PropertyRange(min: min, max: max, step: step),
    );

DevicePropertyRecord copyRecord(DevicePropertyRecord r, Object currentValue) =>
    DevicePropertyRecord(
      code: r.code,
      dataType: r.dataType,
      getSet: r.getSet,
      isEnable: r.isEnable,
      defaultValue: r.defaultValue,
      currentValue: currentValue,
      formFlag: r.formFlag,
      form: r.form,
    );

PtpObjectInfo postViewObjectInfo(int size) => PtpObjectInfo(
      storageId: 0x10001,
      objectFormat: 0x3801,
      protectionStatus: 0,
      objectCompressedSize: size,
      thumbFormat: 0,
      thumbCompressedSize: 0,
      thumbPixWidth: 0,
      thumbPixHeight: 0,
      imagePixWidth: 0,
      imagePixHeight: 0,
      imageBitDepth: 0,
      parentObject: 0,
      associationType: 0,
      associationDesc: 0,
      sequenceNumber: 0,
      filename: 'postview.jpg',
      creationDate: '',
      modificationDate: '',
      keywords: '',
    );

class ControlCall {
  const ControlCall(this.code, this.value);

  final int code;
  final int value;
}

class PropertyWriteCall {
  const PropertyWriteCall(this.code, this.value);

  final int code;
  final Object value;
}

/// One `SDIO_SetContentsTransferMode (0x9212)` call.
class ContentsTransferCall {
  const ContentsTransferCall(this.mode, this.selectType, this.additionalInfo);

  /// `0` closes the mode, `1` opens it.
  final int mode;

  /// `1` = camera, `2` = remote device.
  final int selectType;

  final int additionalInfo;
}

/// In-memory [LiveSession] fake for app-layer capture tests (no sockets).
class FakeCaptureSession implements LiveSession {
  FakeCaptureSession({
    DevicePropertySet? properties,
    Uint8List? payload,
  })  : _properties = properties ?? DevicePropertySet(),
        _payload = payload ?? sonyFrame(kTestJpeg);

  final StreamController<CameraEvent> _events =
      StreamController<CameraEvent>.broadcast();
  DevicePropertySet _properties;
  final Uint8List _payload;

  final Map<int, PtpObjectInfo> objectInfos = <int, PtpObjectInfo>{};
  final Map<int, Uint8List> partialPayloads = <int, Uint8List>{};
  final Map<int, int> controlRejections = <int, int>{};
  final Map<int, int> propertyWriteRejections = <int, int>{};
  int objectPayloadResponseCode = ResponseCode.ok;
  int getObjectInfoResponseCode = ResponseCode.ok;

  void Function(int code, int value)? onControl;
  void Function(int code, Object value)? onPropertyWrite;

  final List<ControlCall> controlCalls = <ControlCall>[];
  final List<PropertyWriteCall> propertyWrites = <PropertyWriteCall>[];

  /// `SDIO_SetContentsTransferMode (0x9212)` calls in arrival order.
  final List<ContentsTransferCall> contentsTransferCalls =
      <ContentsTransferCall>[];
  final List<int> refreshCounts = <int>[];
  int getObjectCalls = 0;
  int freeObjectHandleCalls = 0;
  int freeObjectHandleResponseCode = ResponseCode.ok;
  bool closed = false;
  int _tid = 0;

  void emitEvent(int code) {
    if (!_events.isClosed) {
      _events.add(CameraEvent(code: code, transactionId: 0));
    }
  }

  void setProperties(DevicePropertySet next) => _properties = next;

  /// Replaces one record's current value in place (merged into the table).
  void updateProperty(int code, Object value) {
    final record = _properties[code];
    if (record != null) {
      _properties.merge(<DevicePropertyRecord>[copyRecord(record, value)]);
    }
  }

  TransactionResult _result(int code) => TransactionResult(
        transactionId: ++_tid,
        responseCode: code,
        params: const <int>[],
        data: Uint8List(0),
      );

  @override
  Stream<CameraEvent> get events => _events.stream;

  @override
  DevicePropertySet get properties => _properties;

  @override
  Future<TransactionResult> getObject(int handle) async {
    getObjectCalls++;
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: objectPayloadResponseCode,
      params: const <int>[],
      data: objectPayloadResponseCode == ResponseCode.ok
          ? _payload
          : Uint8List(0),
    );
  }

  @override
  Future<int> refreshProperties({bool changesOnly = true}) async {
    refreshCounts.add(_properties.length);
    return _properties.length;
  }

  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) async {
    final reject = controlRejections[controlCode];
    if (reject != null) return _result(reject);
    controlCalls.add(ControlCall(controlCode, value));
    onControl?.call(controlCode, value);
    return _result(ResponseCode.ok);
  }

  @override
  Future<TransactionResult> setProperty(int code, Object value) async {
    propertyWrites.add(PropertyWriteCall(code, value));
    final reject = propertyWriteRejections[code];
    if (reject != null) return _result(reject);
    final record = _properties[code];
    if (record != null) {
      _properties.merge(<DevicePropertyRecord>[copyRecord(record, value)]);
    }
    onPropertyWrite?.call(code, value);
    return _result(ResponseCode.ok);
  }

  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) async {
    if (getObjectInfoResponseCode != ResponseCode.ok) {
      throw SessionException(
        'GetObjectInfo',
        responseCodeName(getObjectInfoResponseCode),
        code: getObjectInfoResponseCode,
      );
    }
    final info = objectInfos[handle];
    if (info == null) {
      throw SessionException(
          'GetObjectInfo', '未找到对象 0x${handle.toRadixString(16)}',
          code: 0x2009);
    }
    return info;
  }

  @override
  Future<TransactionResult> getPartialObject(
    int handle,
    int offset,
    int size,
  ) async {
    final payload = partialPayloads[handle];
    if (payload == null) return _result(0x2009);
    final end = (offset + size).clamp(0, payload.length);
    final slice = offset >= payload.length
        ? Uint8List(0)
        : Uint8List.fromList(payload.sublist(offset, end));
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: ResponseCode.ok,
      params: const <int>[],
      data: slice,
    );
  }

  @override
  Future<TransactionResult> freeObjectHandle() async {
    freeObjectHandleCalls++;
    return _result(freeObjectHandleResponseCode);
  }

  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) async {
    contentsTransferCalls.add(
      ContentsTransferCall(mode, selectType, additionalInfo),
    );
    final record = _properties[DevicePropCode.contentsTransferEnableStatus];
    if (record != null) {
      _properties.merge(<DevicePropertyRecord>[
        copyRecord(record, mode == 1 ? 1 : 0),
      ]);
    }
    return _result(ResponseCode.ok);
  }

  @override
  Future<void> close() async {
    closed = true;
    unawaited(_events.close());
  }
}
