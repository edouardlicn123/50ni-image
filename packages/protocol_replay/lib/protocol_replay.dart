/// Pure Dart replay engine: serves recorded JSONL fixtures as a fake camera.
///
/// Used only by tests and offline diagnostics; depends on `protocol` but never
/// on Flutter or platform APIs. See `devdocs/design/02-replay-engine.md`.
library;

export 'src/errors.dart';
export 'src/fixture.dart';
export 'src/replay_camera.dart';

/// Package version, kept in sync with `pubspec.yaml`.
const String protocolReplayVersion = '0.0.1';
