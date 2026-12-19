import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/app.dart';
import 'package:kitsune/src/l10n/app_strings.dart';
import 'package:kitsune/src/state/server_store.dart';
import 'package:kitsune/src/util/shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('shellQuote escapes single quotes', () {
    expect(shellQuote("it's"), r"'it'\''s'");
    expect(shellQuote(''), "''");
  });

  test('maskAddress hides the third octet unless revealed', () {
    expect(maskAddress('31.59.106.121', reveal: false), '31.59.•••.121');
    expect(maskAddress('31.59.106.121', reveal: true), '31.59.106.121');
    expect(maskAddress('vpn.example.com', reveal: false), 'vpn.example.com');
  });

  group('resolveLocale', () {
    const supported = AppStrings.supportedLocales;

    test('uses Russian for a Russian device', () {
      expect(resolveLocale(const Locale('ru', 'RU'), supported), const Locale('ru'));
    });

    test('falls back to English otherwise', () {
      expect(resolveLocale(const Locale('de'), supported), const Locale('en'));
      expect(resolveLocale(null, supported), const Locale('en'));
    });
  });
}
