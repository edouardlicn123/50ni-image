/// Device property codes from the A7C property table (139 entries including
/// the `0x0000` Undefined sentinel; 138 concrete properties).
///
/// Values are protocol facts (see `docs/spec/05-device-properties.md`).
abstract final class DevicePropCode {
  static const int undefined = 0x0000;
  static const int compressionSetting = 0x5004;
  static const int whiteBalance = 0x5005;
  static const int fNumber = 0x5007;
  static const int focusMode = 0x500A;
  static const int exposureMeteringMode = 0x500B;
  static const int flashMode = 0x500C;
  static const int exposureProgramMode = 0x500E;
  static const int exposureBiasCompensation = 0x5010;
  static const int stillCaptureMode = 0x5013;
  static const int irisModeSetting = 0xD001;
  static const int shutterModeSetting = 0xD013;
  static const int gainControlSetting = 0xD01C;
  static const int gainBaseIsoSensitivity = 0xD020;
  static const int exposureIndex = 0xD022;
  static const int isoCurrentSensitivity = 0xD023;
  static const int baselookValue = 0xD03C;
  static const int monitorLutSettingAllLine = 0xD04D;
  static const int exposureCtrlTypeSetting = 0xD099;
  static const int flashCompensation = 0xD200;
  static const int dynamicRangeOptimizer = 0xD201;
  static const int imageSize = 0xD203;
  static const int shutterSpeed = 0xD20D;
  static const int batteryLevelIndicator = 0xD20E;
  static const int colorTemperature = 0xD20F;
  static const int biaxialFineTuningGMDirection = 0xD210;
  static const int aspectRatio = 0xD211;
  static const int focusIndication = 0xD213;
  static const int predictedMaximumFileSize = 0xD214;
  static const int shootingFileInfo = 0xD215;
  static const int aeLockIndication = 0xD217;
  static const int batteryRemaining = 0xD218;
  static const int apsCSetting = 0xD219;
  static const int disableIndication = 0xD21A;
  static const int pictureEffect = 0xD21B;
  static const int biaxialFineTuningABDirection = 0xD21C;
  static const int movieRecordingState = 0xD21D;
  static const int isoSensitivity = 0xD21E;
  static const int feLockIndication = 0xD21F;
  static const int liveViewStatus = 0xD221;
  static const int stillImageSaveDestination = 0xD222;
  static const int dateTimeSetting = 0xD223;
  static const int exposureCompensationAbsoluteValue = 0xD224;
  static const int isoSensitivityAbsoluteValue = 0xD226;
  static const int mediaFormatState = 0xD227;
  static const int operatingMode = 0xD228;
  static const int hfrRecordingState = 0xD22A;
  static const int externalSynchronizationState = 0xD22B;
  static const int focusArea = 0xD22C;
  static const int focusMagnifierStatus = 0xD22D;
  static const int focusMagnifierRatioMag1 = 0xD22E;
  static const int currentFocusMagnifierRatio = 0xD22F;
  static const int focusMagnifierPositionXY = 0xD230;
  static const int liveViewDisplayEffect = 0xD231;
  static const int afAreaPositionXY = 0xD232;
  static const int focusMagnifierButtonEnableStatus = 0xD233;
  static const int nearFarEnableStatus = 0xD235;
  static const int afMfHoldButtonEnableStatus = 0xD236;
  static const int cancelPixelShiftShootingButtonEnableStatus = 0xD238;
  static const int pixelShiftShootingMode = 0xD239;
  static const int pixelShiftShootingNumber = 0xD23A;
  static const int pixelShiftShootingInterval = 0xD23B;
  static const int pixelShiftShootingStatus = 0xD23C;
  static const int progressNumberOfPixelShiftShooting = 0xD23D;
  static const int nearModeInPf = 0xD23E;
  static const int pictureProfile = 0xD23F;
  static const int creativeStyle = 0xD240;
  static const int fileFormatMovie = 0xD241;
  static const int recordingSettingMovie = 0xD242;
  static const int hfrRecordingSetting = 0xD243;
  static const int hfrFrameRate = 0xD244;
  static const int hfrPrioritySetting = 0xD245;
  static const int hfrRecTimingTrigger = 0xD246;
  static const int shootModeForMr = 0xD247;
  static const int mediaSlot1Status = 0xD248;
  static const int mediaSlot1RemainingNumberShots = 0xD249;
  static const int mediaSlot1RemainingShootingTime = 0xD24A;
  static const int tcSyncState = 0xD24B;
  static const int focalPosition = 0xD24C;
  static const int dateTimeSettingStatus = 0xD24D;
  static const int awbLockIndication = 0xD24E;
  static const int intervalRecMode = 0xD24F;
  static const int intervalRecStatus = 0xD250;
  static const int deviceOverheatingState = 0xD251;
  static const int jpegQuality = 0xD252;
  static const int fileFormatStill = 0xD253;
  static const int focusMagnifierSetting = 0xD254;
  static const int afTrackingSensitivityStill = 0xD255;
  static const int mediaSlot2Status = 0xD256;
  static const int mediaSlot2RemainingNumberShots = 0xD257;
  static const int mediaSlot2RemainingShootingTime = 0xD258;
  static const int locationInfoLink = 0xD259;
  static const int positionKeySetting = 0xD25A;
  static const int zoomOperationEnableStatus = 0xD25B;
  static const int zoomScale = 0xD25C;
  static const int zoomBarInformation = 0xD25D;
  static const int zoomSpeedRange = 0xD25E;
  static const int zoomSetting = 0xD25F;
  static const int zoomTypeStatus = 0xD260;
  static const int recordingTime = 0xD261;
  static const int wirelessFlashSetting = 0xD262;
  static const int redEyeReduction = 0xD263;
  static const int remoteControlRestrictionStatus = 0xD264;
  static const int onePushAfExecutionState = 0xD265;
  static const int onePushAfOperationEnableStatus = 0xD266;
  static const int liveViewAreaXY = 0xD267;
  static const int liveViewImageQuality = 0xD26A;
  static const int cameraSettingSaveOperationEnableStatus = 0xD271;
  static const int cameraSettingReadOperationEnableStatus = 0xD272;
  static const int cameraSettingSaveReadState = 0xD273;
  static const int ftpSettingSaveOperationEnableStatus = 0xD274;
  static const int ftpSettingReadOperationEnableStatus = 0xD275;
  static const int ftpSettingSaveReadState = 0xD276;
  static const int liveViewUrl = 0xD278;
  static const int highResolutionShutterSpeedSetting = 0xD281;
  static const int highResolutionShutterSpeed = 0xD282;
  static const int functionOfTouchOperation = 0xD283;
  static const int remoteTouchOperationEnableStatus = 0xD284;
  static const int cancelRemoteTouchOperationEnableStatus = 0xD285;
  static const int recordingFrameRateSettingMovie = 0xD286;
  static const int compressionFileFormatStill = 0xD287;
  static const int rawFileType = 0xD288;
  static const int contentsTransferEnableStatus = 0xD295;
  static const int wifiPowerOffEnableStatus = 0xD296;
  static const int movieRecSelfTimer = 0xD29C;
  static const int movieRecSelfTimerCountTime = 0xD29D;
  static const int movieRecSelfTimerContinuous = 0xD29F;
  static const int movieRecSelfTimerStatus = 0xD2A0;
  static const int focusBracketShotNum = 0xD2A1;
  static const int focusBracketFocusRange = 0xD2A2;
  static const int stepZoomMagnificationSetting = 0xD2A3;
  static const int bulbTimerSetting = 0xD2A4;
  static const int bulbExposureTimeSetting = 0xD2A5;
  static const int elapsedBulbExposureTime = 0xD2A6;
  static const int remainingBulbExposureTime = 0xD2A7;
  static const int remainingNoiseReductionTime = 0xD2A8;
  static const int shortVideoLengthSetting = 0xD2B9;
  static const int flickerScanStatus = 0xD2BA;
  static const int flickerScanEnableStatus = 0xD2BB;
}

/// One row of the device property table: numeric code + English name.
class DevicePropertyDescriptor {
  const DevicePropertyDescriptor(this.code, this.name);

  final int code;
  final String name;

  @override
  String toString() => '0x${code.toRadixString(16).padLeft(4, '0')} $name';
}

/// The 139-row device property table (sorted by code).
const List<DevicePropertyDescriptor> devicePropertyTable =
    <DevicePropertyDescriptor>[
  DevicePropertyDescriptor(DevicePropCode.undefined, 'Undefined'),
  DevicePropertyDescriptor(
      DevicePropCode.compressionSetting, 'Compression Setting'),
  DevicePropertyDescriptor(DevicePropCode.whiteBalance, 'White Balance'),
  DevicePropertyDescriptor(DevicePropCode.fNumber, 'F-Number'),
  DevicePropertyDescriptor(DevicePropCode.focusMode, 'Focus Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.exposureMeteringMode, 'Exposure Metering Mode'),
  DevicePropertyDescriptor(DevicePropCode.flashMode, 'Flash Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.exposureProgramMode, 'Exposure Program Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.exposureBiasCompensation, 'Exposure Bias Compensation'),
  DevicePropertyDescriptor(
      DevicePropCode.stillCaptureMode, 'Still Capture Mode'),
  DevicePropertyDescriptor(DevicePropCode.irisModeSetting, 'Iris Mode Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.shutterModeSetting, 'Shutter Mode Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.gainControlSetting, 'Gain Control Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.gainBaseIsoSensitivity, 'Gain Base ISO Sensitivity'),
  DevicePropertyDescriptor(DevicePropCode.exposureIndex, 'Exposure Index'),
  DevicePropertyDescriptor(
      DevicePropCode.isoCurrentSensitivity, 'ISO Current Sensitivity'),
  DevicePropertyDescriptor(DevicePropCode.baselookValue, 'Baselook Value'),
  DevicePropertyDescriptor(DevicePropCode.monitorLutSettingAllLine,
      'Monitor LUT Setting (All Line)'),
  DevicePropertyDescriptor(
      DevicePropCode.exposureCtrlTypeSetting, 'Exposure Ctrl Type Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.flashCompensation, 'Flash Compensation'),
  DevicePropertyDescriptor(
      DevicePropCode.dynamicRangeOptimizer, 'Dynamic Range Optimizer'),
  DevicePropertyDescriptor(DevicePropCode.imageSize, 'Image Size'),
  DevicePropertyDescriptor(DevicePropCode.shutterSpeed, 'Shutter Speed'),
  DevicePropertyDescriptor(
      DevicePropCode.batteryLevelIndicator, 'Battery Level Indicator'),
  DevicePropertyDescriptor(
      DevicePropCode.colorTemperature, 'Color Temperature'),
  DevicePropertyDescriptor(DevicePropCode.biaxialFineTuningGMDirection,
      'Biaxial Fine Tuning G-M Direction'),
  DevicePropertyDescriptor(DevicePropCode.aspectRatio, 'Aspect Ratio'),
  DevicePropertyDescriptor(DevicePropCode.focusIndication, 'Focus Indication'),
  DevicePropertyDescriptor(
      DevicePropCode.predictedMaximumFileSize, 'Predicted Maximum File Size'),
  DevicePropertyDescriptor(
      DevicePropCode.shootingFileInfo, 'Shooting File Info'),
  DevicePropertyDescriptor(
      DevicePropCode.aeLockIndication, 'AELock Indication'),
  DevicePropertyDescriptor(
      DevicePropCode.batteryRemaining, 'Battery Remaining'),
  DevicePropertyDescriptor(DevicePropCode.apsCSetting, 'APS-C Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.disableIndication, 'Disable Indication'),
  DevicePropertyDescriptor(DevicePropCode.pictureEffect, 'Picture Effect'),
  DevicePropertyDescriptor(DevicePropCode.biaxialFineTuningABDirection,
      'Biaxial Fine Tuning A-B Direction'),
  DevicePropertyDescriptor(
      DevicePropCode.movieRecordingState, 'Movie Recording State'),
  DevicePropertyDescriptor(DevicePropCode.isoSensitivity, 'ISO Sensitivity'),
  DevicePropertyDescriptor(
      DevicePropCode.feLockIndication, 'FELock Indication'),
  DevicePropertyDescriptor(DevicePropCode.liveViewStatus, 'LiveView Status'),
  DevicePropertyDescriptor(
      DevicePropCode.stillImageSaveDestination, 'Still Image Save Destination'),
  DevicePropertyDescriptor(DevicePropCode.dateTimeSetting, 'Date/Time Setting'),
  DevicePropertyDescriptor(DevicePropCode.exposureCompensationAbsoluteValue,
      'Exposure Compensation(Absolute value)'),
  DevicePropertyDescriptor(DevicePropCode.isoSensitivityAbsoluteValue,
      'ISO Sensitivity(Absolute value)'),
  DevicePropertyDescriptor(
      DevicePropCode.mediaFormatState, 'Media Format State'),
  DevicePropertyDescriptor(DevicePropCode.operatingMode, 'Operating Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.hfrRecordingState, 'HFR Recording State'),
  DevicePropertyDescriptor(DevicePropCode.externalSynchronizationState,
      'External Synchronization State'),
  DevicePropertyDescriptor(DevicePropCode.focusArea, 'Focus Area'),
  DevicePropertyDescriptor(
      DevicePropCode.focusMagnifierStatus, 'Focus Magnifier Status'),
  DevicePropertyDescriptor(
      DevicePropCode.focusMagnifierRatioMag1, 'Focus Magnifier ratio(MAG1)'),
  DevicePropertyDescriptor(DevicePropCode.currentFocusMagnifierRatio,
      'Current Focus Magnifier ratio'),
  DevicePropertyDescriptor(
      DevicePropCode.focusMagnifierPositionXY, 'Focus Magnifier Position(x,y)'),
  DevicePropertyDescriptor(
      DevicePropCode.liveViewDisplayEffect, 'Live View Display Effect'),
  DevicePropertyDescriptor(
      DevicePropCode.afAreaPositionXY, 'AF Area Position(x,y)'),
  DevicePropertyDescriptor(DevicePropCode.focusMagnifierButtonEnableStatus,
      'Focus Magnifier Button Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.nearFarEnableStatus, 'Near/Far Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.afMfHoldButtonEnableStatus,
      'AF/MF Hold Button Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.cancelPixelShiftShootingButtonEnableStatus,
      'Cancel Pixel Shift Shooting Button Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.pixelShiftShootingMode, 'Pixel Shift Shooting Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.pixelShiftShootingNumber, 'Pixel Shift Shooting Number'),
  DevicePropertyDescriptor(DevicePropCode.pixelShiftShootingInterval,
      'Pixel Shift Shooting Interval'),
  DevicePropertyDescriptor(
      DevicePropCode.pixelShiftShootingStatus, 'Pixel Shift Shooting Status'),
  DevicePropertyDescriptor(DevicePropCode.progressNumberOfPixelShiftShooting,
      'Progress Number of Pixel Shift Shooting'),
  DevicePropertyDescriptor(DevicePropCode.nearModeInPf, 'NEAR Mode in PF'),
  DevicePropertyDescriptor(DevicePropCode.pictureProfile, 'Picture Profile'),
  DevicePropertyDescriptor(DevicePropCode.creativeStyle, 'Creative Style'),
  DevicePropertyDescriptor(
      DevicePropCode.fileFormatMovie, 'File Format(Movie)'),
  DevicePropertyDescriptor(
      DevicePropCode.recordingSettingMovie, 'Recording Setting(Movie)'),
  DevicePropertyDescriptor(
      DevicePropCode.hfrRecordingSetting, 'HFR Recording Setting'),
  DevicePropertyDescriptor(DevicePropCode.hfrFrameRate, 'HFR Frame Rate'),
  DevicePropertyDescriptor(
      DevicePropCode.hfrPrioritySetting, 'HFR Priority Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.hfrRecTimingTrigger, 'HFR REC Timing(Trigger)'),
  DevicePropertyDescriptor(DevicePropCode.shootModeForMr, 'Shoot Mode for MR'),
  DevicePropertyDescriptor(
      DevicePropCode.mediaSlot1Status, 'Media SLOT1 Status'),
  DevicePropertyDescriptor(DevicePropCode.mediaSlot1RemainingNumberShots,
      'Media SLOT1 Remaining number shots'),
  DevicePropertyDescriptor(DevicePropCode.mediaSlot1RemainingShootingTime,
      'Media SLOT1 Remaining shooting time'),
  DevicePropertyDescriptor(DevicePropCode.tcSyncState, 'TC Sync state'),
  DevicePropertyDescriptor(DevicePropCode.focalPosition, 'FocalPosition'),
  DevicePropertyDescriptor(
      DevicePropCode.dateTimeSettingStatus, 'Date Time Setting Status'),
  DevicePropertyDescriptor(
      DevicePropCode.awbLockIndication, 'AWBLock Indication'),
  DevicePropertyDescriptor(DevicePropCode.intervalRecMode, 'Interval REC Mode'),
  DevicePropertyDescriptor(
      DevicePropCode.intervalRecStatus, 'Interval REC Status'),
  DevicePropertyDescriptor(
      DevicePropCode.deviceOverheatingState, 'Device Overheating State'),
  DevicePropertyDescriptor(DevicePropCode.jpegQuality, 'JPEG Quality'),
  DevicePropertyDescriptor(
      DevicePropCode.fileFormatStill, 'File Format(Still)'),
  DevicePropertyDescriptor(
      DevicePropCode.focusMagnifierSetting, 'Focus Magnifier Setting'),
  DevicePropertyDescriptor(DevicePropCode.afTrackingSensitivityStill,
      'AF Tracking Sensitivity(Still)'),
  DevicePropertyDescriptor(
      DevicePropCode.mediaSlot2Status, 'Media SLOT2 Status'),
  DevicePropertyDescriptor(DevicePropCode.mediaSlot2RemainingNumberShots,
      'Media SLOT2 Remaining number shots'),
  DevicePropertyDescriptor(DevicePropCode.mediaSlot2RemainingShootingTime,
      'Media SLOT2 Remaining shooting time'),
  DevicePropertyDescriptor(
      DevicePropCode.locationInfoLink, 'Location Info. Link'),
  DevicePropertyDescriptor(
      DevicePropCode.positionKeySetting, 'Position Key Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.zoomOperationEnableStatus, 'Zoom Operation Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.zoomScale, 'Zoom Scale'),
  DevicePropertyDescriptor(
      DevicePropCode.zoomBarInformation, 'Zoom Bar Information'),
  DevicePropertyDescriptor(DevicePropCode.zoomSpeedRange, 'Zoom Speed Range'),
  DevicePropertyDescriptor(DevicePropCode.zoomSetting, 'Zoom Setting'),
  DevicePropertyDescriptor(DevicePropCode.zoomTypeStatus, 'Zoom Type Status'),
  DevicePropertyDescriptor(DevicePropCode.recordingTime, 'Recording Time'),
  DevicePropertyDescriptor(
      DevicePropCode.wirelessFlashSetting, 'Wireless Flash Setting'),
  DevicePropertyDescriptor(DevicePropCode.redEyeReduction, 'Red Eye Reduction'),
  DevicePropertyDescriptor(DevicePropCode.remoteControlRestrictionStatus,
      'Remote Control Restriction Status'),
  DevicePropertyDescriptor(
      DevicePropCode.onePushAfExecutionState, 'One-push AF Execution State'),
  DevicePropertyDescriptor(DevicePropCode.onePushAfOperationEnableStatus,
      'One-push AF Operation Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.liveViewAreaXY, 'Liveview Area(x,y)'),
  DevicePropertyDescriptor(
      DevicePropCode.liveViewImageQuality, 'Liveview Image Quality'),
  DevicePropertyDescriptor(
      DevicePropCode.cameraSettingSaveOperationEnableStatus,
      'Camera-Setting Save Operation Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.cameraSettingReadOperationEnableStatus,
      'Camera-Setting Read Operation Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.cameraSettingSaveReadState,
      'Camera-Setting Save/Read State'),
  DevicePropertyDescriptor(DevicePropCode.ftpSettingSaveOperationEnableStatus,
      'FTP-Setting Save Operation Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.ftpSettingReadOperationEnableStatus,
      'FTP-Setting Read Operation Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.ftpSettingSaveReadState, 'FTP-Setting Save/Read State'),
  DevicePropertyDescriptor(DevicePropCode.liveViewUrl, 'LiveView URL'),
  DevicePropertyDescriptor(DevicePropCode.highResolutionShutterSpeedSetting,
      'High Resolution Shutter Speed Setting'),
  DevicePropertyDescriptor(DevicePropCode.highResolutionShutterSpeed,
      'High Resolution Shutter Speed'),
  DevicePropertyDescriptor(
      DevicePropCode.functionOfTouchOperation, 'Function of Touch Operation'),
  DevicePropertyDescriptor(DevicePropCode.remoteTouchOperationEnableStatus,
      'Remote Touch Operation Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.cancelRemoteTouchOperationEnableStatus,
      'Cancel Remote Touch Operation Enable Status'),
  DevicePropertyDescriptor(DevicePropCode.recordingFrameRateSettingMovie,
      'Recording Frame Rate Setting(Movie)'),
  DevicePropertyDescriptor(DevicePropCode.compressionFileFormatStill,
      'Compression File Format(Still)'),
  DevicePropertyDescriptor(DevicePropCode.rawFileType, 'RAW File Type'),
  DevicePropertyDescriptor(DevicePropCode.contentsTransferEnableStatus,
      'Contents Transfer Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.wifiPowerOffEnableStatus, 'WiFi Power OFF Enable Status'),
  DevicePropertyDescriptor(
      DevicePropCode.movieRecSelfTimer, 'Movie Rec Self Timer'),
  DevicePropertyDescriptor(DevicePropCode.movieRecSelfTimerCountTime,
      'Movie Rec Self Timer Count Time'),
  DevicePropertyDescriptor(DevicePropCode.movieRecSelfTimerContinuous,
      'Movie Rec Self Timer Continuous'),
  DevicePropertyDescriptor(
      DevicePropCode.movieRecSelfTimerStatus, 'Movie Rec Self Timer Status'),
  DevicePropertyDescriptor(
      DevicePropCode.focusBracketShotNum, 'Focus Bracket Shot Num'),
  DevicePropertyDescriptor(
      DevicePropCode.focusBracketFocusRange, 'Focus Bracket Focus Range'),
  DevicePropertyDescriptor(DevicePropCode.stepZoomMagnificationSetting,
      'Step Zoom Magnification Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.bulbTimerSetting, 'Bulb Timer Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.bulbExposureTimeSetting, 'Bulb Exposure Time Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.elapsedBulbExposureTime, 'Elapsed Bulb Exposure Time'),
  DevicePropertyDescriptor(
      DevicePropCode.remainingBulbExposureTime, 'Remaining Bulb Exposure Time'),
  DevicePropertyDescriptor(DevicePropCode.remainingNoiseReductionTime,
      'Remaining Noise Reduction Time'),
  DevicePropertyDescriptor(
      DevicePropCode.shortVideoLengthSetting, 'Short Video Length Setting'),
  DevicePropertyDescriptor(
      DevicePropCode.flickerScanStatus, 'Flicker Scan Status'),
  DevicePropertyDescriptor(
      DevicePropCode.flickerScanEnableStatus, 'Flicker Scan Enable Status'),
];

final Map<int, DevicePropertyDescriptor> _devicePropertiesByCode = Map<int,
    DevicePropertyDescriptor>.unmodifiable(<int, DevicePropertyDescriptor>{
  for (final descriptor in devicePropertyTable) descriptor.code: descriptor,
});

/// Looks up a table row; returns `null` for unknown codes.
DevicePropertyDescriptor? devicePropertyDescriptor(int code) =>
    _devicePropertiesByCode[code];

/// English name for [code], or `Unknown(0x....)`.
String devicePropertyName(int code) {
  final descriptor = _devicePropertiesByCode[code];
  if (descriptor != null) return descriptor.name;
  return 'Unknown(0x${code.toRadixString(16).padLeft(4, '0')})';
}

/// Whether [code] is one of the 139 table entries.
bool isKnownDeviceProperty(int code) =>
    _devicePropertiesByCode.containsKey(code);
