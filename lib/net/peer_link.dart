import 'dart:async';

/// A two-way, ordered, reliable text connection to one other device.
abstract interface class PeerLink {
  /// Incoming messages. Listen once. Nothing is lost before that.
  Stream<String> get messages;

  /// Sends [message], or drops it if the link is already closed.
  void send(String message);

  /// Completes when either side closes the link or it breaks.
  Future<void> get done;

  Future<void> close();
}

/// Shared behaviour of the real links: buffering and closing exactly once.
abstract class BasePeerLink implements PeerLink {
  final _incoming = StreamController<String>();
  final _done = Completer<void>();

  bool get isClosed => _done.isCompleted;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  Future<void> get done => _done.future;

  void receive(String message) {
    if (!isClosed) _incoming.add(message);
  }

  void markClosed() {
    if (isClosed) return;
    _done.complete();
    _incoming.close();
  }
}

/// Two ends of an in-memory link. Used by tests.
class MemoryLink extends BasePeerLink {
  MemoryLink._();

  static (MemoryLink, MemoryLink) pair() {
    final a = MemoryLink._(), b = MemoryLink._();
    a._other = b;
    b._other = a;
    return (a, b);
  }

  late final MemoryLink _other;

  @override
  void send(String message) {
    if (isClosed) return;
    scheduleMicrotask(() => _other.receive(message));
  }

  @override
  Future<void> close() async {
    markClosed();
    // After anything already sent.
    scheduleMicrotask(_other.markClosed);
  }
}
