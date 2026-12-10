import 'package:go_router/go_router.dart';

import 'features/auth/auth_screens.dart';
import 'features/committees/committee_shell.dart';
import 'features/committees/create_committee_screen.dart';
import 'features/committees/join_screen.dart';
import 'features/gate/gate_screens.dart';
import 'features/home/home_screen.dart';
import 'features/session/session_controller.dart';

const _authRoutes = {'/login', '/signup', '/forgot'};
const _gateRoutes = {'/splash', '/maintenance', '/update'};

/// Pure redirect rule, kept separate so it can be unit tested.
String? redirectFor({
  required String location,
  required GateStatus gate,
  required bool signedIn,
  required bool profileLoaded,
  required bool profileError,
  required bool mustChangePassword,
  required bool blocked,
}) {
  String? go(String to) => location == to ? null : to;

  if (gate == GateStatus.loading) return go('/splash');
  if (gate == GateStatus.maintenance) return go('/maintenance');
  if (gate == GateStatus.forceUpdate) return go('/update');
  if (!signedIn) return _authRoutes.contains(location) ? null : '/login';
  if (!profileLoaded || profileError) return go('/splash');
  if (blocked) return go('/blocked');
  if (mustChangePassword) return go('/change-password');
  if (_authRoutes.contains(location) ||
      _gateRoutes.contains(location) ||
      location == '/' ||
      location == '/change-password' ||
      location == '/blocked') {
    return '/home';
  }
  return null;
}

GoRouter buildRouter(SessionController s) => GoRouter(
      initialLocation: '/splash',
      refreshListenable: s,
      redirect: (context, state) => redirectFor(
        location: state.matchedLocation,
        gate: s.gate,
        signedIn: s.session != null,
        profileLoaded: s.profileLoaded,
        profileError: s.profileError != null,
        mustChangePassword: s.profile?.mustChangePassword ?? false,
        blocked: s.profile?.isBlocked ?? false,
      ),
      routes: [
        // Only reached when redirectFor lets it through; the redirect sends it on.
        GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
        GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
        GoRoute(path: '/maintenance', builder: (_, _) => const MaintenanceScreen()),
        GoRoute(path: '/update', builder: (_, _) => const ForceUpdateScreen()),
        GoRoute(path: '/blocked', builder: (_, _) => const BlockedScreen()),
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/signup', builder: (_, _) => const SignupScreen()),
        GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
        GoRoute(path: '/change-password', builder: (_, _) => const MustChangePasswordScreen()),
        GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
        GoRoute(path: '/create', builder: (_, _) => const CreateCommitteeScreen()),
        GoRoute(path: '/join', builder: (_, _) => const JoinScreen()),
        GoRoute(path: '/c/:id', builder: (_, s) => CommitteeShell(committeeId: s.pathParameters['id']!)),
      ],
    );
