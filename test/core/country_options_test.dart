import 'package:flutter_test/flutter_test.dart';
import 'package:hum_live_app/core/country_options.dart';

void main() {
  group('HUM LIVE worldwide country options', () {
    test('contains a broad global list without duplicate names', () {
      expect(humLiveCountries.length, greaterThanOrEqualTo(190));
      expect(humLiveCountries.toSet().length, humLiveCountries.length);
    });

    test('includes countries across the approved regions', () {
      for (final country in [
        'Pakistan',
        'Kazakhstan',
        'United Kingdom',
        'South Africa',
        'United States',
        'Brazil',
        'Australia',
        'New Zealand',
      ]) {
        expect(humLiveCountries, contains(country));
      }
    });

    test('keeps All Countries as a UI option rather than a country record', () {
      expect(humLiveCountries, isNot(contains('All Countries')));
    });
  });
}
