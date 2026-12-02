import 'package:atrament/core/providers/note_provider.dart';
import 'package:atrament/core/services/engagement_service.dart';
import 'package:atrament/platform/interstitial_service.dart';
import 'package:atrament/widgets/banner_ad_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/controlled_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('banner retry backoff', () {
    test('retries three times with growing delays, then stops', () {
      expect(bannerRetryDelay(0), const Duration(seconds: 30));
      expect(bannerRetryDelay(1), const Duration(seconds: 60));
      expect(bannerRetryDelay(2), const Duration(seconds: 120));
      expect(bannerRetryDelay(3), isNull);
      expect(bannerRetryDelay(-1), isNull);
    });
  });

  group('App Store ID', () {
    test('the all-zero placeholder counts as "not set"', () {
      expect(
        EngagementService.appStoreIdFromUrl('https://apps.apple.com/app/id0000000000'),
        isNull,
      );
    });

    test('a real ID is extracted from the URL', () {
      expect(
        EngagementService.appStoreIdFromUrl('https://apps.apple.com/app/id1234567890'),
        '1234567890',
      );
      expect(
        EngagementService.appStoreIdFromUrl(
          'https://apps.apple.com/us/app/atrament/id1234567890?mt=8',
        ),
        '1234567890',
      );
    });

    test('a URL without an ID gives null', () {
      expect(EngagementService.appStoreIdFromUrl('https://example.com'), isNull);
    });
  });

  group('what counts toward the interstitial ad', () {
    late NoteProvider provider;
    final note = testNote('n1', 'A note');
    final t0 = DateTime(2026, 11, 21, 12, 0);
    var clock = DateTime(2026, 11, 21, 12, 0);
    var attempts = 0;

    // The provider records the action without waiting for it, so let the
    // ad service finish its work before looking at the result.
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 40));

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final ads = InterstitialService.instance;
      ads.resetCountersForTesting();
      clock = t0;
      attempts = 0;
      ads.clockForTesting = () => clock;
      ads.showAttemptForTesting = () async {
        attempts++;
        return true;
      };
      provider = NoteProvider(storage: ControlledStorage());
    });

    tearDown(() {
      provider.dispose();
      InterstitialService.instance.resetCountersForTesting();
    });

    test('a normal save counts (exit, background, rename and move all use it)',
        () async {
      await provider.saveNote(note, plainTextContent: 'x');
      await settle();

      expect(attempts, 1);
    });

    test('only the editor\'s silent autosave is excluded', () async {
      await provider.saveNote(
        note,
        plainTextContent: 'x',
        countsAsUserSave: false,
      );
      await settle();

      expect(attempts, 0);
    });

    test('an autosave never makes an ad due, but the next real save does',
        () async {
      await provider.saveNote(note, plainTextContent: 'x');
      await settle();
      expect(attempts, 1);

      // Ten minutes later an ad could show again: an autosave must not
      // trigger it, a real save must.
      clock = t0.add(const Duration(minutes: 10));
      await provider.saveNote(
        note,
        plainTextContent: 'x',
        countsAsUserSave: false,
      );
      await settle();
      expect(attempts, 1);

      await provider.saveNote(note, plainTextContent: 'x');
      await settle();
      expect(attempts, 2);
    });
  });
}
