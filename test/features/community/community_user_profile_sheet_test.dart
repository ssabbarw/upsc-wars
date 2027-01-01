import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/core/providers/super_user_provider.dart';
import 'package:upsc_wars/features/community/domain/entities/community_user.dart';
import 'package:upsc_wars/features/community/providers/user_block_providers.dart';
import 'package:upsc_wars/features/community/widgets/community_user_profile_sheet.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  const sampleUser = CommunityUser(
    email: 'peer@example.com',
    name: 'Peer',
    photoUrl: '',
    lastOnlineTime: 1,
    acceptingBattleInvites: true,
    isInBattleTill: null,
    appVersion: null,
    telegram: null,
    instagram: null,
    optionalContact: null,
    status: 'hey',
    openChallengeTimestamp: null,
    openChallengeSubject: null,
  );

  Future<void> pumpProfileSheet(
    WidgetTester tester, {
    required bool isAdmin,
    CommunityUser user = sampleUser,
  }) async {
    final router = GoRouter(
      initialLocation: '/community',
      routes: [
        GoRoute(
          path: '/community',
          builder: (context, state) {
            return Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  return TextButton(
                    onPressed: () {
                      showCommunityUserProfileSheet(
                        context,
                        ref,
                        user,
                        currentUserEmail: 'admin@example.com',
                      );
                    },
                    child: const Text('Open user'),
                  );
                },
              ),
            );
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isSuperUserProvider.overrideWithValue(isAdmin),
          blockedUserEmailsProvider.overrideWith(_EmptyBlockedUserEmails.new),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open user'));
    await tester.pumpAndSettle();
  }

  testWidgets('Admin sees user email and can copy it', (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await pumpProfileSheet(tester, isAdmin: true);

    expect(find.text('peer@example.com'), findsOneWidget);
    final copyButton = find.byTooltip('Copy email');
    expect(copyButton, findsOneWidget);

    await tester.tap(copyButton);
    await tester.pumpAndSettle();

    expect(copiedText, 'peer@example.com');
    expect(find.text('Copied peer@example.com'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Non-admin does not see user email or copy button', (
    tester,
  ) async {
    await pumpProfileSheet(tester, isAdmin: false);

    expect(find.text('peer@example.com'), findsNothing);
    expect(find.byTooltip('Copy email'), findsNothing);
  });

  testWidgets('Admin does not see empty email row', (tester) async {
    const userWithoutEmail = CommunityUser(
      email: '   ',
      name: 'No Email',
      photoUrl: '',
      lastOnlineTime: 1,
      acceptingBattleInvites: true,
      isInBattleTill: null,
      appVersion: null,
      telegram: null,
      instagram: null,
      optionalContact: null,
      status: 'hey',
      openChallengeTimestamp: null,
      openChallengeSubject: null,
    );

    await pumpProfileSheet(tester, isAdmin: true, user: userWithoutEmail);

    expect(find.byTooltip('Copy email'), findsNothing);
    expect(find.byIcon(Icons.email_outlined), findsNothing);
  });
}

class _EmptyBlockedUserEmails extends BlockedUserEmailsNotifier {
  @override
  Future<Set<String>> build() async => const <String>{};
}
