import 'dart:async';
import 'dart:io';

import 'package:signaling_server/signaling_server.dart';

const _usage = '''
Velvet River matchmaking server.

  dart run bin/server.dart [--port 9000] [--web ../../build/web]

  --port  Port to listen on. The PORT environment variable also works.
  --web   Folder with the web build, to serve the game itself as well.
''';

void main(List<String> args) => runZonedGuarded(
  () => _run(args),
  // Whatever one client manages to break, the others stay connected.
  (error, stack) => stderr.writeln('$error\n$stack'),
);

Future<void> _run(List<String> args) async {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final port = int.tryParse(
    option('port') ?? Platform.environment['PORT'] ?? '9000',
  );
  if (args.contains('--help') || port == null) {
    stdout.write(_usage);
    exit(port == null ? 64 : 0);
  }
  final web = option('web');
  if (web != null && !File('$web/index.html').existsSync()) {
    stderr.writeln('No index.html in $web. Run "flutter build web" first.');
    exit(66);
  }
  final server = await SignalingServer.start(port: port, webRoot: web);
  stdout.writeln('Matchmaking on ws://localhost:${server.port}/peerjs');
  if (web != null) stdout.writeln('Game on http://localhost:${server.port}/');
}
