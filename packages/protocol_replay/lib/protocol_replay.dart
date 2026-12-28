/// Pure Dart replay engine: serves recorded JSONL fixtures as a fake camera.
///
/// Used only by tests and offline diagnostics; depends on `protocol` but never
/// on Flutter or platform APIs. M0-4 fills in the fixture reader and fake
/// camera; M0-3 produces the fixtures.
library;

/// Package version, kept in sync with `pubspec.yaml`.
const String protocolReplayVersion = '0.0.1';
