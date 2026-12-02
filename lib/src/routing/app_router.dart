import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:memorialkeeper/src/middleware/app_route_observer.dart';
import 'package:memorialkeeper/src/routing/global_navigator.dart';
import 'package:memorialkeeper/src/routing/app_routes.dart';

import 'package:memorialkeeper/src/features/auth/presentation/screens/login_screen.dart';
import 'package:memorialkeeper/src/features/auth/presentation/screens/signup_screen.dart';
import 'package:memorialkeeper/src/features/auth/presentation/screens/forgot_password_screen.dart';

import 'package:memorialkeeper/src/features/home/presentation/screens/main_nav_screen.dart';
import 'package:memorialkeeper/src/features/onboarding/presentation/screens/onboarding_page.dart';

import 'package:memorialkeeper/src/shared/widgets/ui/ui_showcase_screen.dart';
import 'package:flutter/foundation.dart';

import 'package:memorialkeeper/src/features/memorials/domain/entities/memorial.dart';
import 'package:memorialkeeper/src/features/memorials/presentation/screens/add_edit_memorial_screen.dart';
import 'package:memorialkeeper/src/features/memorials/presentation/screens/memorial_profile_screen.dart';
import 'package:memorialkeeper/src/features/legal/domain/entities/legal_content.dart';
import 'package:memorialkeeper/src/features/legal/presentation/screens/legal_content_screen.dart';

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: AppRoutes.home,
  observers: <NavigatorObserver>[AppRouteObserver()],
  routes: <RouteBase>[
    GoRoute(
      path: AppRoutes.onboarding,
      name: 'onboarding',
      builder: (context, state) => const OnboardingPage(),
    ),
    GoRoute(
      path: AppRoutes.login,
      name: 'login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: AppRoutes.signup,
      name: 'signup',
      builder: (context, state) => const SignupScreen(),
    ),
    GoRoute(
      path: AppRoutes.forgotPassword,
      name: 'forgotPassword',
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: AppRoutes.home,
      name: 'home',
      builder: (context, state) => const MainNavScreen(),
    ),
    GoRoute(
      path: AppRoutes.addMemorial,
      name: 'addMemorial',
      builder: (context, state) => AddEditMemorialScreen(
        existingMemorial: state.extra as Memorial?,
      ),
    ),
    GoRoute(
      path: AppRoutes.memorialDetail,
      name: 'memorialDetail',
      builder: (context, state) => MemorialProfileScreen(
        memorial: state.extra as Memorial,
      ),
    ),
    GoRoute(
      path: AppRoutes.privacyPolicy,
      name: 'privacyPolicy',
      builder: (context, state) =>
          const LegalContentScreen(type: LegalDocumentType.privacy),
    ),
    GoRoute(
      path: AppRoutes.terms,
      name: 'terms',
      builder: (context, state) =>
          const LegalContentScreen(type: LegalDocumentType.terms),
    ),
    if (kDebugMode)
      GoRoute(
        path: AppRoutes.uiShowcase,
        name: 'uiShowcase',
        builder: (context, state) => const UiShowcaseScreen(),
      ),
  ],
);
