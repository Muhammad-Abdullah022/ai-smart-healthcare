import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../providers/auth_provider.dart';
import '../../screens/auth/forgot_password_screen.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/auth/register_screen.dart';
import '../../screens/admin/admin_panel_screen.dart';
import '../../screens/consult/consultation_screen.dart';
import '../../screens/consult/issues_screen.dart';
import '../../screens/consult/doctor_panel_screens.dart';
import '../../screens/family/blood_donor_screen.dart';
import '../../screens/family/family_screen.dart';
import '../../screens/family/vaccines_screen.dart';
import '../../screens/family/weekly_summary_screen.dart';
import '../../screens/home/home_screen.dart';
import '../../screens/home/main_shell.dart';
import '../../screens/modules/module_screen.dart';
import '../../screens/notifications/notifications_screen.dart';
import '../../screens/onboarding/onboarding_screen.dart';
import '../../screens/profile/edit_profile_screen.dart';
import '../../screens/profile/profile_screen.dart';
import '../../screens/records/records_screen.dart';
import '../../screens/search/search_screen.dart';
import '../../screens/settings/consent_screen.dart';
import '../../screens/settings/settings_screen.dart';
import '../../screens/splash/splash_screen.dart';
import 'feature_screens.dart';
import '../../core/i18n/lang.dart';

/// Screens anyone can open without logging in.
const _publicRoutes = {'/onboarding', '/login', '/register', '/forgot-password'};

/// Decides where the user is allowed to be. Kept separate so it can be unit tested.
/// The patient app's tabs. Doctors and admins have their own panels instead.
const _patientTabs = {'/home', '/records', '/notifications', '/profile'};

String? authRedirect({
  required AuthStatus status,
  required bool onboardingSeen,
  required String location,
  String home = '/home',
}) {
  if (status == AuthStatus.unknown) {
    return location == '/splash' ? null : '/splash';
  }
  if (status == AuthStatus.unauthenticated) {
    if (!onboardingSeen) return location == '/onboarding' ? null : '/onboarding';
    if (_publicRoutes.contains(location) && location != '/onboarding') return null;
    return '/login';
  }
  // Logged in: keep the user out of splash / login / onboarding.
  // Three panels from one login: /admin, /doctor-panel, or the patient app (/home).
  if (location == '/splash' || _publicRoutes.contains(location)) return home;
  if (home != '/home' && _patientTabs.contains(location)) return home;
  if (home == '/home' && (location == '/admin' || location == '/doctor-panel')) return '/home';
  if (home == '/doctor-panel' && location == '/admin') return home;
  return null;
}

GoRouter createRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) => authRedirect(
      status: auth.status,
      onboardingSeen: auth.onboardingSeen,
      location: state.matchedLocation,
      home: (auth.user?.isAdmin ?? false)
          ? '/admin'
          : (auth.user?.isDoctor ?? false)
              ? '/doctor-panel'
              : '/home',
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      GoRoute(path: '/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, __) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/records', builder: (_, __) => const RecordsScreen())]),
          StatefulShellBranch(
              routes: [GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen())]),
        ],
      ),
      GoRoute(
        path: '/profile/edit',
        // On web the page can be rebuilt from the address bar, where `extra` is lost:
        // then load the profile again instead of crashing (grey screen).
        builder: (_, state) => state.extra is Profile
            ? EditProfileScreen(profile: state.extra! as Profile)
            : const _EditProfileLoader(),
      ),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(path: '/settings/consent', builder: (_, __) => const ConsentScreen()),
      GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
      GoRoute(path: '/consultations', builder: (_, __) => const MyConsultationsScreen()),
      GoRoute(path: '/doctor-panel', builder: (_, __) => const DoctorPanelScreen()),
      GoRoute(path: '/admin', builder: (_, __) => const AdminPanelScreen()),
      GoRoute(path: '/issues', builder: (_, __) => const MyIssuesScreen()),
      GoRoute(path: '/family', builder: (_, __) => const FamilyScreen()),
      GoRoute(path: '/vaccines', builder: (_, __) => const VaccinesScreen()),
      GoRoute(path: '/blood', builder: (_, __) => const BloodDonorScreen()),
      GoRoute(path: '/blood/request/:id', builder: (_, __) => const BloodDonorScreen(initialTab: 1)),
      GoRoute(path: '/summary', builder: (_, __) => const WeeklySummaryScreen()),
      GoRoute(
        path: '/consultation/:id',
        builder: (_, state) => ConsultationScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/module/:id',
        builder: (_, state) => ModuleScreen(moduleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/feature/:number',
        builder: (_, state) => screenForFeature(int.tryParse(state.pathParameters['number']!) ?? 0),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text(tr('Page not found'))),
    ),
  );
}


class _EditProfileLoader extends StatelessWidget {
  const _EditProfileLoader();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Profile>(
      future: context.read<AuthProvider>().repository.getProfile(),
      builder: (context, snap) {
        if (snap.hasData) return EditProfileScreen(profile: snap.data!);
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            child: snap.hasError
                ? Text('Could not load your profile. Please go back and try again.')
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}
