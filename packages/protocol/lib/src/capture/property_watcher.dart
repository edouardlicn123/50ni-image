import 'dart:async';
import 'capture_session.dart';

import '../event/event_channel.dart';
import '../sdio/property_codec.dart';
import 'capture_exception.dart';

/// Waits for camera state to satisfy a predicate, driven by property-change
/// events with a periodic `0x9209 [1]` refresh as the fallback.
///
/// Reads the merged [CameraSession.properties] table after each refresh; the
/// incremental dataset only contains changed records, so the full table is
/// always evaluated.
class PropertyWatcher {
  PropertyWatcher(
    this.session, {
    this.pollInterval = const Duration(milliseconds: 200),
  });

  final CaptureSession session;
  final Duration pollInterval;

  /// Events that can indicate a property refresh is needed:
  /// `0xC203` (`SDIE_ObjectPropChanged`), `0x4006` (PTP DevicePropChanged)
  /// and `0x400D` (`CaptureComplete`).
  static bool isPropertyEvent(CameraEvent event) =>
      event.code == EventCode.sdieObjectPropChanged ||
      event.code == 0x4006 ||
      event.code == EventCode.captureComplete;

  /// Loops `refreshProperties(changesOnly: true)` until [predicate] is true,
  /// waking early on a relevant event and otherwise polling every
  /// [pollInterval]. Throws [CaptureException] with [timeoutHint] on timeout.
  Future<DevicePropertySet> waitFor({
    required bool Function(DevicePropertySet properties) predicate,
    required Duration timeout,
    String stage = '等待属性更新',
    String? timeoutHint,
  }) async {
    final deadline = DateTime.now().add(timeout);
    var eventPending = false;
    Completer<void>? wake;
    final sub = session.events.listen((event) {
      if (!isPropertyEvent(event)) return;
      eventPending = true;
      final waiter = wake;
      if (waiter != null && !waiter.isCompleted) waiter.complete();
    });
    try {
      while (true) {
        await session.refreshProperties(changesOnly: true);
        if (predicate(session.properties)) return session.properties;

        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw CaptureException(
            stage,
            '等待超时（${timeout.inMilliseconds}ms）',
            hint: timeoutHint,
          );
        }
        if (eventPending) {
          eventPending = false;
          continue;
        }

        final waitFor = remaining < pollInterval ? remaining : pollInterval;
        final completer = Completer<void>();
        wake = completer;
        Timer? timer;
        timer = Timer(waitFor, () {
          if (!completer.isCompleted) completer.complete();
        });
        await completer.future;
        timer.cancel();
        wake = null;
        eventPending = false;
      }
    } finally {
      // Cancellation takes effect synchronously; do not await the returned
      // future (it never completes under flutter_test's fake-async zone).
      unawaited(sub.cancel());
    }
  }
}
