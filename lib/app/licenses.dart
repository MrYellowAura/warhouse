import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled fonts to the app's licence page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in const [
      ('Roboto', 'Roboto_LICENSE.txt'),
      ('Roboto Condensed', 'RobotoCondensed_LICENSE.txt'),
    ]) {
      final text = await rootBundle.loadString('assets/fonts/$file');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
}
