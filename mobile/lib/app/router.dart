import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/mobile_shell.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/onboarding_state.dart';
import '../features/splash_screen.dart';
import '../features/super_admin/super_admin_home.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final seen = ref.read(onboardingSeenProvider);
      final loc = state.matchedLocation;

      // Still booting either provider → stay on splash
      if (auth is AuthLoading || seen == null) {
        return loc == '/splash' ? null : '/splash';
      }

      // Signed in → home (or admin)
      if (auth is AuthSignedIn) {
        final isPlatform = auth.user.kind == 'platform';
        final target = isPlatform ? '/admin' : '/home';
        if (loc == '/login' || loc == '/splash' || loc == '/tutorial') {
          return target;
        }
        if (isPlatform && loc.startsWith('/home')) return '/admin';
        if (!isPlatform && loc.startsWith('/admin')) return '/home';
        return null;
      }

      // Signed out → first install shows tutorial, else login
      if (!seen) {
        return loc == '/tutorial' ? null : '/tutorial';
      }
      return loc == '/login' ? null : '/login';
    },
    refreshListenable: _NotifierRefresh(ref),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/tutorial',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        // Mobile-first redesign: floating glass bottom nav, gradient
        // FAB, grid-of-features "More" tab. Phones + tablets use this.
        // Desktop (Windows / macOS / Linux) keeps the original sidebar
        // HomeScreen because that UI is denser and works better on a
        // mouse/keyboard-driven big screen.
        builder: (context, state) {
          final isDesktop = !kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.windows ||
                  defaultTargetPlatform == TargetPlatform.macOS ||
                  defaultTargetPlatform == TargetPlatform.linux);
          return isDesktop ? const HomeScreen() : const MobileShell();
        },
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const SuperAdminHome(),
      ),
    ],
  );
});

/// Bridges Riverpod state changes into go_router's refresh system.
class _NotifierRefresh extends ChangeNotifier {
  _NotifierRefresh(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
    ref.listen(onboardingSeenProvider, (_, _) => notifyListeners());
  }
}
