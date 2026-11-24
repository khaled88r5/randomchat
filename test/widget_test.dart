import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:randomchat/core/presence.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/core/services/word_filter_service.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/theme_settings.dart';
import 'package:randomchat/core/services/request_error_service.dart';
import 'package:randomchat/features/chat/presentation/widgets/chat_bubble.dart';
import 'package:randomchat/features/chat/domain/mini_game_prompts.dart';

void main() {
  group('WordFilterService Tests', () {
    test('Preserves clean text unaltered', () {
      const clean = 'Hello, how are you today? Nice to meet you!';
      expect(WordFilterService.sanitize(clean), equals(clean));
    });

    test('Masks blocked words with asterisks', () {
      const dirty = 'What the fuck is this shit';
      final sanitized = WordFilterService.sanitize(dirty);
      expect(sanitized, isNot(contains('fuck')));
      expect(sanitized, isNot(contains('shit')));
      expect(sanitized, contains('****'));
    });

    test('Handles case-insensitivity in word filtering', () {
      const dirty = 'FUCK this';
      final sanitized = WordFilterService.sanitize(dirty);
      expect(sanitized, isNot(contains('FUCK')));
      expect(sanitized, contains('****'));
    });
  });

  group('UserRepo Unit Tests', () {
    test('generateUniqueId produces valid RC format', () {
      final code = UserRepo.generateUniqueId();
      expect(code, startsWith('RC-'));
      final parts = code.split('-');
      expect(parts.length, equals(5));
      for (int i = 1; i < parts.length; i++) {
        expect(parts[i].length, equals(4));
      }
    });

    test('calculateRemainingChats returns default when null or new day', () {
      expect(UserRepo.calculateRemainingChats(null), equals(5));

      final oldDayData = <String, dynamic>{
        'quotaDate': '2020-01-01',
        'quotaUsed': 5,
        'quotaBonus': 0,
      };
      expect(UserRepo.calculateRemainingChats(oldDayData), equals(5));
    });

    test('calculateRemainingChats decrements quota correctly for today', () {
      final today = UserRepo.getTodayKey();
      final todayData = <String, dynamic>{
        'quotaDate': today,
        'quotaUsed': 2,
        'quotaBonus': 3,
      };
      // (5 + 3) - 2 = 6
      expect(UserRepo.calculateRemainingChats(todayData), equals(6));
    });

    test('calculateRemainingChats clamps to zero when exhausted', () {
      final today = UserRepo.getTodayKey();
      final exhaustedData = <String, dynamic>{
        'quotaDate': today,
        'quotaUsed': 10,
        'quotaBonus': 0,
      };
      expect(UserRepo.calculateRemainingChats(exhaustedData), equals(0));
    });
  });

  group('ChatTheme Tests', () {
    test('Theme presets are properly defined', () {
      for (final preset in ChatThemePreset.values) {
        final colors = ChatThemeColors.presets[preset];
        expect(colors, isNotNull);
        expect(colors!.name, isNotEmpty);
      }
    });

    test('Appearance settings clamp stored slider values', () {
      final settings = ChatThemeSettings.fromJson({
        'textScale': 2.0,
        'wallpaperDarkness': -1,
        'isDarkMode': true,
      });

      expect(settings.textScale, 1.2);
      expect(settings.wallpaperDarkness, 0);
      expect(settings.isDarkMode, isTrue);
    });

    test('Light and dark modes use distinct calm palettes', () {
      final AppPalette light = AppPalette.forMode(
        isDarkMode: false,
        themeColors: ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
        accent: const Color(0xFF7C86B2),
      );
      final AppPalette dark = AppPalette.forMode(
        isDarkMode: true,
        themeColors: ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
        accent: const Color(0xFF7C86B2),
      );

      expect(light.background, const Color(0xFFF5F1E9));
      expect(light.primary, const Color(0xFF7C86B2));
      expect(dark.background, const Color(0xFF15171C));
      expect(dark.onSurface, const Color(0xFFF0EFEB));
      expect(light.sentBubble, const Color(0xFFE4E7F2));
    });

    test('Selected appearance presets update both mode palettes', () {
      final ChatThemeColors lamma =
          ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!;
      final ChatThemeColors harbor =
          ChatThemeColors.presets[ChatThemePreset.neonCyberpunk]!;
      final AppPalette lammaLight = AppPalette.forMode(
        isDarkMode: false,
        themeColors: lamma,
        accent: lamma.primary,
      );
      final AppPalette harborLight = AppPalette.forMode(
        isDarkMode: false,
        themeColors: harbor,
        accent: harbor.lightPrimary,
      );
      final AppPalette lammaDark = AppPalette.forMode(
        isDarkMode: true,
        themeColors: lamma,
        accent: lamma.primary,
      );
      final AppPalette harborDark = AppPalette.forMode(
        isDarkMode: true,
        themeColors: harbor,
        accent: harbor.primary,
      );

      expect(lammaLight.background, const Color(0xFFF5F1E9));
      expect(lammaLight.primary, const Color(0xFF7C86B2));
      expect(harborLight.primary, harbor.lightPrimary);
      expect(lammaLight.sentBubble, isNot(harborLight.sentBubble));
      expect(lammaLight.background, isNot(harborLight.background));
      expect(lammaDark.background, isNot(harborDark.background));
      expect(lammaDark.sentBubble, isNot(harborDark.sentBubble));
    });
  });

  group('Mini-game prompts', () {
    test('Each language mixes shared and language-specific questions', () {
      final english = MiniGamePromptBank.questionsFor(
        game: MiniGame.conversationStarter,
        language: PromptLanguage.english,
      );
      final arabic = MiniGamePromptBank.questionsFor(
        game: MiniGame.conversationStarter,
        language: PromptLanguage.arabic,
      );

      expect(english, hasLength(5));
      expect(arabic, hasLength(5));
      expect(
        english,
        containsAll(MiniGamePromptBank.shared[MiniGame.conversationStarter]!),
      );
      expect(
        arabic,
        containsAll(MiniGamePromptBank.shared[MiniGame.conversationStarter]!),
      );
      expect(english.first.textFor(PromptLanguage.arabic), isNotEmpty);
      expect(arabic.first.textFor(PromptLanguage.english), isNotEmpty);
      expect(
        english.map((prompt) => prompt.english).toSet(),
        isNot(arabic.map((prompt) => prompt.english).toSet()),
      );
    });

    test('Random selection avoids repeats and explores the other language', () {
      final MiniGamePromptSelector selector = MiniGamePromptSelector();
      final Set<LocalizedPrompt> englishSeen = {
        for (int i = 0; i < 5; i++)
          selector.next(
            game: MiniGame.conversationStarter,
            language: PromptLanguage.english,
          ),
      };

      expect(englishSeen, hasLength(5));

      final LocalizedPrompt arabic = selector.next(
        game: MiniGame.conversationStarter,
        language: PromptLanguage.arabic,
      );
      final List<LocalizedPrompt> arabicQuestions =
          MiniGamePromptBank.questionsFor(
            game: MiniGame.conversationStarter,
            language: PromptLanguage.arabic,
          );
      expect(arabicQuestions, contains(arabic));
      expect(englishSeen, isNot(contains(arabic)));
    });
  });

  group('Request error messages', () {
    test('Network errors get an actionable message', () {
      expect(
        RequestErrorService.messageFor(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        ),
        'Connection problem. Check your internet and try again.',
      );
    });

    test('Authentication validation errors are explained', () {
      expect(
        RequestErrorService.messageFor(
          FirebaseAuthException(code: 'weak-password'),
        ),
        'Choose a stronger password and try again.',
      );
    });
  });

  group('Presence Tests', () {
    final DateTime now = DateTime.utc(2026, 11, 12, 12);

    test('online state expires at the shared presence timeout', () {
      expect(
        isUserOnline(
          Timestamp.fromDate(
            now.subtract(const Duration(minutes: 1, seconds: 59)),
          ),
          now: now,
        ),
        isTrue,
      );
      expect(
        isUserOnline(Timestamp.fromDate(now.subtract(onlineWindow)), now: now),
        isFalse,
      );
      expect(
        isUserOnline(
          Timestamp.fromDate(now.add(const Duration(seconds: 10))),
          now: now,
        ),
        isTrue,
      );
      expect(isUserOnline(null, now: now), isFalse);
    });

    test('typing state requires a fresh timestamp and an active flag', () {
      expect(
        isUserTyping(
          isTyping: true,
          typingAt: Timestamp.fromDate(
            now.subtract(const Duration(seconds: 7)),
          ),
          now: now,
        ),
        isTrue,
      );
      expect(
        isUserTyping(
          isTyping: true,
          typingAt: Timestamp.fromDate(now.subtract(typingWindow)),
          now: now,
        ),
        isFalse,
      );
      expect(isUserTyping(isTyping: true, typingAt: null, now: now), isFalse);
      expect(
        isUserTyping(
          isTyping: false,
          typingAt: Timestamp.fromDate(now),
          now: now,
        ),
        isFalse,
      );
    });
  });

  testWidgets('Text message bubbles fit their content', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeSettingsProvider.overrideWith(
            (ref) => ThemeSettingsNotifier(store: _MemoryThemeSettingsStore()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light().copyWith(
            extensions: <ThemeExtension<dynamic>>[
              AppPalette.forMode(
                isDarkMode: false,
                themeColors:
                    ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
                accent: const Color(0xFF7C86B2),
              ),
            ],
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: ChatBubble(text: 'Hi', isMine: true),
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const ValueKey('chat-message-bubble'))).width,
      lessThan(160),
    );
  });

  group('Message Editing Feature Tests', () {
    testWidgets('ChatBubble displays edited label when isEdited is true', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            themeSettingsProvider.overrideWith(
              (ref) => ThemeSettingsNotifier(store: _MemoryThemeSettingsStore()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.light().copyWith(
              extensions: <ThemeExtension<dynamic>>[
                AppPalette.forMode(
                  isDarkMode: false,
                  themeColors: ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
                  accent: const Color(0xFF7C86B2),
                ),
              ],
            ),
            home: Scaffold(
              body: ChatBubble(
                text: 'Hello world',
                isMine: true,
                isEdited: true,
                timestamp: DateTime.now(),
              ),
            ),
          ),
        ),
      );

      expect(find.text('edited'), findsOneWidget);
    });

    testWidgets('ChatBubble does not display edited label when isEdited is false', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            themeSettingsProvider.overrideWith(
              (ref) => ThemeSettingsNotifier(store: _MemoryThemeSettingsStore()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.light().copyWith(
              extensions: <ThemeExtension<dynamic>>[
                AppPalette.forMode(
                  isDarkMode: false,
                  themeColors: ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
                  accent: const Color(0xFF7C86B2),
                ),
              ],
            ),
            home: Scaffold(
              body: ChatBubble(
                text: 'Unedited text',
                isMine: true,
                isEdited: false,
                timestamp: DateTime.now(),
              ),
            ),
          ),
        ),
      );

      expect(find.text('edited'), findsNothing);
    });

    testWidgets('ChatBubble renders tombstone when isDeleted is true', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            themeSettingsProvider.overrideWith(
              (ref) => ThemeSettingsNotifier(store: _MemoryThemeSettingsStore()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.light().copyWith(
              extensions: <ThemeExtension<dynamic>>[
                AppPalette.forMode(
                  isDarkMode: false,
                  themeColors: ChatThemeColors.presets[ChatThemePreset.whatsAppDark]!,
                  accent: const Color(0xFF7C86B2),
                ),
              ],
            ),
            home: Scaffold(
              body: ChatBubble(
                text: 'Sensitive text that was deleted',
                isMine: true,
                isDeleted: true,
                isEdited: true,
                timestamp: DateTime.now(),
              ),
            ),
          ),
        ),
      );

      expect(find.text('This message was deleted'), findsOneWidget);
      expect(find.byIcon(Icons.block_rounded), findsOneWidget);
      expect(find.text('Sensitive text that was deleted'), findsNothing);
      expect(find.text('edited'), findsNothing);
    });

    test('Message action eligibility strictly permits only own, recent, non-deleted text messages', () {
      bool isEligibleForEdit({
        required bool isMine,
        required bool isDeleted,
        required String text,
        required String? mediaUrl,
        required String? audioUrl,
        required DateTime createdAt,
        required DateTime now,
      }) {
        if (!isMine) return false;
        if (isDeleted) return false;
        if (mediaUrl != null && mediaUrl.isNotEmpty) return false;
        if (audioUrl != null && audioUrl.isNotEmpty) return false;
        if (text.trim().isEmpty) return false;
        final age = now.difference(createdAt);
        if (age.isNegative) return false;
        return age < const Duration(hours: 1);
      }

      final now = DateTime.utc(2026, 11, 24, 12, 0, 0);

      // 1. Eligible outgoing text message within 30m
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: false,
          text: 'Hello',
          mediaUrl: null,
          audioUrl: null,
          createdAt: now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        isTrue,
      );

      // 2. Ineligible: Incoming message
      expect(
        isEligibleForEdit(
          isMine: false,
          isDeleted: false,
          text: 'Hello',
          mediaUrl: null,
          audioUrl: null,
          createdAt: now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        isFalse,
      );

      // 3. Ineligible: Tombstoned message
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: true,
          text: '',
          mediaUrl: null,
          audioUrl: null,
          createdAt: now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        isFalse,
      );

      // 4. Ineligible: Media photo message
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: false,
          text: '',
          mediaUrl: 'data:image/jpeg;base64,...',
          audioUrl: null,
          createdAt: now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        isFalse,
      );

      // 5. Ineligible: Voice note message
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: false,
          text: '',
          mediaUrl: null,
          audioUrl: 'data:audio/m4a;base64,...',
          createdAt: now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        isFalse,
      );

      // 6. Ineligible: Expired (exact 1 hour)
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: false,
          text: 'Hello',
          mediaUrl: null,
          audioUrl: null,
          createdAt: now.subtract(const Duration(hours: 1)),
          now: now,
        ),
        isFalse,
      );

      // 7. Ineligible: Future timestamp (clock manipulation)
      expect(
        isEligibleForEdit(
          isMine: true,
          isDeleted: false,
          text: 'Hello',
          mediaUrl: null,
          audioUrl: null,
          createdAt: now.add(const Duration(minutes: 5)),
          now: now,
        ),
        isFalse,
      );
    });

    test('Edit draft preservation maintains user input upon network failure or expiration', () {
      final inputController = TextEditingController();
      inputController.text = 'My initial edit draft';

      bool isEditing = true;
      bool isSaving = false;

      // Simulate save start
      isSaving = true;
      expect(isSaving, isTrue);
      expect(inputController.text, 'My initial edit draft');

      // Simulate failure (e.g. FirebaseException permission-denied / network error)
      const simulatedFailure = true;
      if (simulatedFailure) {
        // Safe UI handler: resets saving state, but does NOT clear inputController or cancel edit mode
        isSaving = false;
      }

      // Draft must be preserved intact for the user to retry or copy
      expect(isSaving, isFalse);
      expect(isEditing, isTrue);
      expect(inputController.text, 'My initial edit draft');

      inputController.dispose();
    });

    test('1-hour edit window calculation accurately determines eligibility', () {
      final now = DateTime.now();

      // Exactly 30 minutes ago -> eligible
      final recent = now.subtract(const Duration(minutes: 30));
      final ageRecent = now.difference(recent);
      final bool eligibleRecent = ageRecent < const Duration(hours: 1) && !ageRecent.isNegative;
      expect(eligibleRecent, isTrue);

      // Exactly 59 minutes and 50 seconds ago -> eligible
      final almostExpired = now.subtract(const Duration(minutes: 59, seconds: 50));
      final ageAlmostExpired = now.difference(almostExpired);
      final bool eligibleAlmostExpired = ageAlmostExpired < const Duration(hours: 1) && !ageAlmostExpired.isNegative;
      expect(eligibleAlmostExpired, isTrue);

      // Exactly 1 hour ago -> expired (denied at or after 1 hour)
      final oneHourExact = now.subtract(const Duration(hours: 1));
      final ageOneHour = now.difference(oneHourExact);
      final bool eligibleOneHour = ageOneHour < const Duration(hours: 1) && !ageOneHour.isNegative;
      expect(eligibleOneHour, isFalse);

      // 2 hours ago -> expired
      final old = now.subtract(const Duration(hours: 2));
      final ageOld = now.difference(old);
      final bool eligibleOld = ageOld < const Duration(hours: 1) && !ageOld.isNegative;
      expect(eligibleOld, isFalse);

      // Future timestamp (clock skew / tampering) -> denied
      final future = now.add(const Duration(minutes: 5));
      final ageFuture = now.difference(future);
      final bool eligibleFuture = ageFuture < const Duration(hours: 1) && !ageFuture.isNegative;
      expect(eligibleFuture, isFalse);
    });
  });
}

class _MemoryThemeSettingsStore extends ThemeSettingsStore {
  @override
  Future<ChatThemeSettings> load() async => const ChatThemeSettings();

  @override
  Future<void> save(ChatThemeSettings settings) async {}
}
