/// Errors raised by the offline replay engine.
library;

/// The fixture text is not valid JSONL v1 fixture data.
class FixtureFormatException implements Exception {
  FixtureFormatException(this.message);

  final String message;

  @override
  String toString() => 'FixtureFormatException: $message';
}

/// The fixture cannot be replayed, or the client broke the scripted exchange.
class ReplayException implements Exception {
  ReplayException(this.message);

  final String message;

  @override
  String toString() => 'ReplayException: $message';
}

/// The client sent a packet that does not match the next recorded `c2s` packet.
class ReplayMismatchException extends ReplayException {
  ReplayMismatchException(super.message);

  @override
  String toString() => 'ReplayMismatchException: $message';
}
