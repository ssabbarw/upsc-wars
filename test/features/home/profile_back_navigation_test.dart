import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upsc_wars/core/providers/app_bootstrap.dart';
import 'package:upsc_wars/core/providers/package_info_provider.dart';
import 'package:upsc_wars/core/providers/prelims_date_provider.dart';
import 'package:upsc_wars/core/providers/super_user_provider.dart';
import 'package:upsc_wars/core/router/app_router.dart';
import 'package:upsc_wars/features/daily_ca/domain/daily_ca_generate_config.dart';
import 'package:upsc_wars/features/daily_ca/providers/daily_ca_admin_providers.dart';
import 'package:upsc_wars/features/home/providers/auth_providers.dart';
import 'package:upsc_wars/features/home/screens/profile_screen.dart';
import 'package:upsc_wars/features/home/screens/settings_screen.dart';
import 'package:upsc_wars/features/test_series/providers/test_series_providers.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  test('appRouterProvider keeps the same GoRouter when super-user flips', () async {
    final identityController = StateController(
      const AuthRouterIdentity(authReady: true, isSuperUser: false),
    );
    final identityProvider = NotifierProvider<_TestAuthIdentityNotifier, AuthRouterIdentity>(
      () => _TestAuthIdentityNotifier(identityController),
    );

    final container = ProviderContainer(
      overrides: [
        appBootstrapProvider.overrideWith((ref) async {}),
        authRouterIdentityProvider.overrideWith(
          (ref) => ref.watch(identityProvider),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(appBootstrapProvider.future);
    final routerBefore = container.read(appRouterProvider);

    // Simulate signing in as a super user (flips isSuperUser false → true).
    container
        .read(identityProvider.notifier)
        .set(const AuthRouterIdentity(authReady: true, isSuperUser: true));
    final routerAfterSignIn = container.read(appRouterProvider);
    expect(identical(routerAfterSignIn, routerBefore), isTrue);

    // Simulate signing out as a super user (flips isSuperUser true → false).
    container
        .read(identityProvider.notifier)
        .set(const AuthRouterIdentity(authReady: true, isSuperUser: false));
    final routerAfterSignOut = container.read(appRouterProvider);
    expect(identical(routerAfterSignOut, routerBefore), isTrue);
  });

  testWidgets(
    'ProfileScreen back button navigates to Home even without a back stack',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final authStream = StreamController<User?>.broadcast();
      addTearDown(authStream.close);

      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: Center(child: Text('Home page')),
            ),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateChangesProvider.overrideWith((ref) => authStream.stream),
            packageInfoProvider.overrideWith(
              (ref) async => PackageInfo(
                appName: 'UPSC Wars',
                packageName: 'in.upscwars.app',
                version: '1.0.0',
                buildNumber: '1',
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      authStream.add(null);
      await tester.pumpAndSettle();

      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('Home page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SettingsScreen back button navigates to Home even without a back stack',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final authStream = StreamController<User?>.broadcast();
      addTearDown(authStream.close);

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: Center(child: Text('Home page')),
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateChangesProvider.overrideWith((ref) => authStream.stream),
            isSuperUserProvider.overrideWithValue(false),
            dailyCaGenerateConfigProvider.overrideWith(
              (ref) => Stream.value(DailyCaGenerateConfig.fromMap(null)),
            ),
            ownedSeriesIdsProvider.overrideWith(
              _EmptyOwnedSeriesNotifier.new,
            ),
            prelimsDateProvider.overrideWith(
              (ref) async => DateTime(2027, 5, 31),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      authStream.add(null);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('Home page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class StateController<T> {
  StateController(this.value);
  T value;
}

class _TestAuthIdentityNotifier extends Notifier<AuthRouterIdentity> {
  _TestAuthIdentityNotifier(this._controller);
  final StateController<AuthRouterIdentity> _controller;

  @override
  AuthRouterIdentity build() => _controller.value;

  void set(AuthRouterIdentity next) {
    _controller.value = next;
    state = next;
  }
}

class _EmptyOwnedSeriesNotifier extends OwnedSeriesNotifier {
  @override
  Future<Set<String>> build() async => const <String>{};
}
