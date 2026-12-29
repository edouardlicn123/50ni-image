/// Pure Dart device profiles and capability models.
///
/// V1 targets Sony ILCE-7C (A7C) only:
/// - [A7cProfile] exposes the 139-entry property table;
/// - [CameraCapabilities] derives supported operations/events/properties from
///   a live protocol session instead of hard-coding camera behaviour.
library;

export 'src/a7c_profile.dart';

/// Package version, kept in sync with `pubspec.yaml`.
const String deviceVersion = '0.0.1';
