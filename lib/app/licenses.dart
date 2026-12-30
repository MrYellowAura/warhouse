import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled fonts, and the native library where it is part of the app,
/// to the app's licence page. Desktops have a file for the latter.
void registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in const [
      ('Roboto', 'Roboto_LICENSE.txt'),
      ('Roboto Condensed', 'RobotoCondensed_LICENSE.txt'),
    ]) {
      final text = await rootBundle.loadString('assets/fonts/$file');
      yield LicenseEntryWithLineBreaks([font], text);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      yield LicenseEntryWithLineBreaks(const [
        'libdatachannel',
        'Mbed TLS',
      ], await rootBundle.loadString('assets/licenses/native.txt'));
    }
  });
}
