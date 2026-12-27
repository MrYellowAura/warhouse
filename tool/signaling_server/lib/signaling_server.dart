import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Introduces devices to each other so they can connect directly. Speaks the
/// PeerJS server protocol and never sees any game traffic.
///
/// Optionally serves a folder of static files (the web build) from the same
/// port, so one process is a complete website.
class SignalingServer {
  SignalingServer._(this._http, this._webRoot, this._expireAfter);

  static Future<SignalingServer> start({
    Object? address,
    int port = 9000,
    String? webRoot,
    Duration expireAfter = const Duration(seconds: 5),
  }) async {
    final http = await HttpServer.bind(
      address ?? InternetAddress.anyIPv6,
      port,
    );
    final server = SignalingServer._(
      http,
      webRoot == null ? null : Directory(webRoot).absolute.path,
      expireAfter,
    );
    http.listen(server._serve, onError: (_) {});
    return server;
  }

  static const _maxPeers = 5000;
  static const _maxMessage = 64 * 1024;
  static const _maxWaiting = 64;
  static const _silenceLimit = Duration(seconds: 60);
  static const _relayed = {'OFFER', 'ANSWER', 'CANDIDATE', 'LEAVE'};

  final HttpServer _http;
  final String? _webRoot;

  /// How long a message waits for somebody who is not connected (yet).
  final Duration _expireAfter;
  final Map<String, _Peer> _peers = {};
  final Map<String, List<Map<String, Object?>>> _waiting = {};

  int get port => _http.port;
  int get peerCount => _peers.length;

  Future<void> close() async {
    _peers.values.toList().forEach(_drop);
    await _http.close(force: true);
  }

  Future<void> _serve(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path.endsWith('/peerjs') &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        _connect(
          await WebSocketTransformer.upgrade(request),
          request.uri.queryParameters,
        );
      } else if (path == '/health') {
        request.response.write('ok');
        await request.response.close();
      } else {
        await _serveFile(request);
      }
    } on Exception {
      // One bad request must not take the server down.
    }
  }

  // Peers ---------------------------------------------------------------------

  void _connect(WebSocket socket, Map<String, String> query) {
    final id = query['id'] ?? '';
    final token = query['token'] ?? '';
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id) ||
        token.isEmpty ||
        token.length > 64 ||
        _peers.length >= _maxPeers) {
      socket
        ..add(
          jsonEncode({
            'type': 'ERROR',
            'payload': {'msg': 'Refused'},
          }),
        )
        ..close();
      return;
    }
    final existing = _peers[id];
    if (existing != null) {
      if (existing.token != token) {
        socket
          ..add(
            jsonEncode({
              'type': 'ID-TAKEN',
              'payload': {'msg': 'ID is taken'},
            }),
          )
          ..close();
        return;
      }
      // The same device again, after losing its connection.
      _drop(existing);
    }
    final peer = _Peer(id, token, socket);
    _peers[id] = peer;
    _expectSignOfLife(peer);
    peer.send({'type': 'OPEN'});
    (_waiting.remove(id) ?? const []).forEach(peer.send);
    socket.listen(
      (data) => _receive(peer, data),
      onError: (_) => _drop(peer),
      onDone: () => _drop(peer),
      cancelOnError: true,
    );
  }

  /// Forgets [peer] at once, without waiting for it to close its side.
  void _drop(_Peer peer, [int code = WebSocketStatus.normalClosure]) {
    if (identical(_peers[peer.id], peer)) _peers.remove(peer.id);
    peer.close(code);
  }

  void _expectSignOfLife(_Peer peer) {
    peer.silence?.cancel();
    peer.silence = Timer(_silenceLimit, () => _drop(peer));
  }

  void _receive(_Peer from, Object? data) {
    if (from.isClosed) return;
    if (data is! String || data.length > _maxMessage || !from.withinLimits()) {
      _drop(from, WebSocketStatus.policyViolation);
      return;
    }
    _expectSignOfLife(from);
    final Object? json;
    try {
      json = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (json is! Map) return;
    final type = json['type'];
    final to = json['dst'];
    if (!_relayed.contains(type) || to is! String) return;
    final message = {
      'type': type,
      'src': from.id,
      'dst': to,
      'payload': json['payload'],
    };
    final receiver = _peers[to];
    if (receiver != null) {
      receiver.send(message);
    } else {
      _hold(from, to, message);
    }
  }

  void _hold(_Peer from, String to, Map<String, Object?> message) {
    if (_waiting.length >= _maxPeers) return;
    final queue = _waiting[to] ??= [];
    if (queue.length >= _maxWaiting) return;
    queue.add(message);
    Timer(_expireAfter, () {
      final waiting = _waiting[to];
      if (waiting == null || !waiting.remove(message)) return;
      if (waiting.isEmpty) _waiting.remove(to);
      if (message['type'] == 'OFFER') {
        from.send({'type': 'EXPIRE', 'src': to, 'dst': from.id});
      }
    });
  }

  // Website -------------------------------------------------------------------

  static final _types = {
    'html': ContentType.html,
    'js': ContentType('text', 'javascript', charset: 'utf-8'),
    'mjs': ContentType('text', 'javascript', charset: 'utf-8'),
    'css': ContentType('text', 'css', charset: 'utf-8'),
    'json': ContentType.json,
    'wasm': ContentType('application', 'wasm'),
    'png': ContentType('image', 'png'),
    'webp': ContentType('image', 'webp'),
    'svg': ContentType('image', 'svg+xml'),
    'ico': ContentType('image', 'x-icon'),
    'mp3': ContentType('audio', 'mpeg'),
    'ttf': ContentType('font', 'ttf'),
    'otf': ContentType('font', 'otf'),
  };

  /// The file for [uri], or null if there is none or it is outside [root].
  static File? _resolve(String root, Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    // Segments are already decoded, so they can contain anything.
    if (segments.any((s) => s == '..' || s.contains(RegExp(r'[/\\\x00]')))) {
      return null;
    }
    var file = File([root, ...segments].join(Platform.pathSeparator));
    // Pages inside the app are all index.html.
    if (!file.existsSync() && !(segments.lastOrNull ?? '').contains('.')) {
      file = File([root, 'index.html'].join(Platform.pathSeparator));
    }
    if (!file.existsSync()) return null;
    // A link inside the folder must not lead out of it either.
    final base = Directory(root).resolveSymbolicLinksSync();
    return file.resolveSymbolicLinksSync().startsWith(
          '$base${Platform.pathSeparator}',
        )
        ? file
        : null;
  }

  Future<void> _serveFile(HttpRequest request) async {
    final response = request.response;
    final file = _webRoot == null ? null : _resolve(_webRoot, request.uri);
    if (file == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final modified = file.lastModifiedSync();
    final since = request.headers.ifModifiedSince;
    response.headers
      ..contentType = _types[file.path.split('.').last] ?? ContentType.binary
      ..set(HttpHeaders.cacheControlHeader, 'no-cache')
      ..set(HttpHeaders.lastModifiedHeader, HttpDate.format(modified))
      ..set('X-Content-Type-Options', 'nosniff');
    if (since != null &&
        !modified.toUtc().isAfter(since.add(const Duration(seconds: 1)))) {
      response.statusCode = HttpStatus.notModified;
      await response.close();
      return;
    }
    response.contentLength = file.lengthSync();
    if (request.method != 'HEAD') await response.addStream(file.openRead());
    await response.close();
  }
}

class _Peer {
  _Peer(this.id, this.token, this.socket);

  final String id;
  final String token;
  final WebSocket socket;
  Timer? silence;
  bool isClosed = false;

  int _count = 0;
  DateTime _windowStart = DateTime.now();

  /// Does nothing once the connection is closed, as a socket would throw.
  void send(Map<String, Object?> message) {
    if (!isClosed) socket.add(jsonEncode(message));
  }

  void close(int code) {
    if (isClosed) return;
    isClosed = true;
    silence?.cancel();
    socket.close(code);
  }

  /// At most 300 messages in ten seconds.
  bool withinLimits() {
    final now = DateTime.now();
    if (now.difference(_windowStart) > const Duration(seconds: 10)) {
      _windowStart = now;
      _count = 0;
    }
    return ++_count <= 300;
  }
}
