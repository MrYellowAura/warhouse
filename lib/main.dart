import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'app/services.dart';
import 'services/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final services = AppServices(await Store.open());
  services.audio.start();
  runApp(VelvetRiverApp(services: services, joinCode: _joinCodeFromLink()));
}

/// The code in `https://.../?join=CODE`, when the web app was opened that way.
String? _joinCodeFromLink() {
  if (!kIsWeb) return null;
  final code = Uri.base.queryParameters['join']?.trim() ?? '';
  return code.isEmpty ? null : code;
}
