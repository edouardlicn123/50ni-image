import 'dart:async';

import '../packet/object_info.dart';
import '../event/event_channel.dart';
import '../sdio/property_codec.dart';
import '../transaction/transaction_engine.dart';

/// Narrow session surface used by the M4 capture controllers.
///
/// [CameraSession] implements this interface; keeping it narrow lets the app
/// layer and tests substitute a lightweight fake without a full PTP/IP stack.
abstract class CaptureSession {
  /// Current merged device property table.
  DevicePropertySet get properties;

  /// Decoded camera events (`0xC203`, `0x4006`, `0x400D`, ...).
  Stream<CameraEvent> get events;

  /// Refreshes the property table via `SDIO_GetAllExtDevicePropInfo`.
  Future<int> refreshProperties({bool changesOnly = true});

  /// `SDIO_ControlDevice (0x9207)`.
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  });

  /// `SDIO_SetExtDevicePropValue (0x9205)`.
  Future<TransactionResult> setProperty(int code, Object value);

  /// `GetObjectInfo (0x1008)`.
  Future<PtpObjectInfo> getObjectInfo(int handle);

  /// `GetPartialObject (0x101B)`.
  Future<TransactionResult> getPartialObject(int handle, int offset, int size);

  /// `SDIO_FreeObjectHandle (0x920C)`: releases the temporary PostView object
  /// handle after a preview has been downloaded, so the camera can expose the
  /// next shot's preview. Official PostViewStream issues this unconditionally
  /// after a completed (or cancelled) preview transfer.
  Future<TransactionResult> freeObjectHandle();

  /// `SDIO_SetContentsTransferMode (0x9212)`: switches the camera's
  /// content transfer mode.
  ///
  /// Content transfer mode puts the body into "importing images from the
  /// connected device" and **disables the shutter release**, so a session
  /// that only wants to shoot must keep it off. [mode] `0` closes it,
  /// `1` opens it.
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  });
}
