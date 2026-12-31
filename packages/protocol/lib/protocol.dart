/// Pure Dart implementation of the Sony PTP/IP camera protocol.
///
/// Hard constraints (see `devdocs/design/00-ui-stack-decision.md`):
/// - depends only on the Dart SDK (`dart:io` / `dart:async` allowed);
/// - no Flutter, no third-party runtime packages, no platform channels.
///
/// M0-4 provides the [Transport] interface; M1 fills in
/// `lib/src/{packet,transaction,sdio,event,session,model}`.
library;

export 'src/capture/capture_exception.dart';
export 'src/capture/capture_session.dart';
export 'src/capture/no_shot_diagnosis.dart';
export 'src/capture/post_view.dart';
export 'src/capture/property_controls.dart';
export 'src/capture/property_watcher.dart';
export 'src/capture/recording_controller.dart';
export 'src/capture/shooting_controller.dart';
export 'src/event/event_channel.dart';
export 'src/liveview/camera_status.dart';
export 'src/liveview/live_view.dart';
export 'src/liveview/live_view_poller.dart';
export 'src/model/device_property_code.dart';
export 'src/packet/device_info.dart';
export 'src/packet/frame.dart';
export 'src/packet/object_info.dart';
export 'src/packet/packets.dart';
export 'src/sdio/property_codec.dart';
export 'src/session/camera_session.dart';
export 'src/session/diagnostics.dart';
export 'src/session/guid_store.dart';
export 'src/session/handshake.dart';
export 'src/session/pairing.dart';
export 'src/session/probe.dart';
export 'src/transaction/transaction_engine.dart';
export 'src/transport/frame_channel.dart';
export 'src/transport/socket_transport.dart';
export 'src/transport/transport.dart';

/// Package version, kept in sync with `pubspec.yaml`.
const String protocolVersion = '0.0.1';
