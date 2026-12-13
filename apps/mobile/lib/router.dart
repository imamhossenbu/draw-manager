import 'package:flutter/widgets.dart' show Page;
import 'package:go_router/go_router.dart';

import 'core/motion.dart';
import 'features/auth/auth_screens.dart';
import 'features/committees/add_offline_member_screen.dart';
import 'features/committees/committee_settings_screen.dart';
import 'features/committees/committee_shell.dart';
import 'features/committees/create_committee_screen.dart';
import 'features/committees/invite_screen.dart';
import 'features/committees/join_requests_screen.dart';
import 'features/committees/join_screen.dart';
import 'features/committees/member_detail_screen.dart';
import 'features/gate/gate_screens.dart';
import 'features/home/home_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/session/session_controller.dart';
import 'widgets/not_found_screen.dart';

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

/// `/c/:id?tab=kisti|draw`: the committee screen, opened on the asked tab.
Page<void> committeePage(GoRouterState s) => appPage(
      s,
      CommitteeShell(
        committeeId: s.pathParameters['id']!,
        initialTab: committeeTabFromQuery(s.uri.queryParameters['tab']),
      ),
    );

GoRouter buildRouter(SessionController s) => GoRouter(
      initialLocation: '/splash',
      refreshListenable: s,
      errorBuilder: (_, _) => const NotFoundScreen(),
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
        GoRoute(path: '/', pageBuilder: (_, s) => appPage(s, const SplashScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/splash', pageBuilder: (_, s) => appPage(s, const SplashScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/maintenance', pageBuilder: (_, s) => appPage(s, const MaintenanceScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/update', pageBuilder: (_, s) => appPage(s, const ForceUpdateScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/blocked', pageBuilder: (_, s) => appPage(s, const BlockedScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/login', pageBuilder: (_, s) => appPage(s, const LoginScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/signup', pageBuilder: (_, s) => appPage(s, const SignupScreen())),
        GoRoute(path: '/forgot', pageBuilder: (_, s) => appPage(s, const ForgotPasswordScreen())),
        GoRoute(path: '/change-password', pageBuilder: (_, s) => appPage(s, const MustChangePasswordScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/home', pageBuilder: (_, s) => appPage(s, const HomeScreen(), motion: PageMotion.fadeThrough)),
        GoRoute(path: '/notifications', pageBuilder: (_, s) => appPage(s, const NotificationsScreen())),
        GoRoute(path: '/profile', pageBuilder: (_, s) => appPage(s, const ProfileScreen())),
        GoRoute(path: '/create', pageBuilder: (_, s) => appPage(s, const CreateCommitteeScreen())),
        GoRoute(path: '/join', pageBuilder: (_, s) => appPage(s, const JoinScreen())),
        GoRoute(path: '/c/:id', pageBuilder: (_, s) => committeePage(s)),
        GoRoute(path: '/c/:id/invite', pageBuilder: (_, s) => appPage(s, InviteScreen(committeeId: s.pathParameters['id']!))),
        GoRoute(path: '/c/:id/requests', pageBuilder: (_, s) => appPage(s, JoinRequestsScreen(committeeId: s.pathParameters['id']!))),
        GoRoute(path: '/c/:id/add-member', pageBuilder: (_, s) => appPage(s, AddOfflineMemberScreen(committeeId: s.pathParameters['id']!))),
        GoRoute(
          path: '/c/:id/member/:mid',
          pageBuilder: (_, s) =>
              appPage(s, MemberDetailScreen(committeeId: s.pathParameters['id']!, memberId: s.pathParameters['mid']!)),
        ),
        GoRoute(path: '/c/:id/settings', pageBuilder: (_, s) => appPage(s, CommitteeSettingsScreen(committeeId: s.pathParameters['id']!))),
      ],
    );
