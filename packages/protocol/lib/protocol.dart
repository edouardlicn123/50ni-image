/// Pure Dart implementation of the Sony PTP/IP camera protocol.
///
/// Hard constraints (see `devdocs/design/00-ui-stack-decision.md`):
/// - depends only on the Dart SDK (`dart:io` / `dart:async` allowed);
/// - no Flutter, no third-party runtime packages, no platform channels.
///
/// M1 will fill in `lib/src/{packet,transaction,sdio,event,session,transport,model}`.
library;

/// Package version, kept in sync with `pubspec.yaml`.
const String protocolVersion = '0.0.1';
