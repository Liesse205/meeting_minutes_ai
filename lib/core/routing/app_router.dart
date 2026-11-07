import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/group.dart';
import '../../models/meeting.dart';
import '../../providers/auth_provider.dart';
import '../../screens/auth/forgot_password_screen.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/auth/onboarding_screen.dart';
import '../../screens/auth/register_screen.dart';
import '../../screens/auth/splash_screen.dart';
import '../../screens/groups/create_group_screen.dart';
import '../../screens/groups/group_details_screen.dart';
import '../../screens/groups/team_progress_screen.dart';
import '../../screens/meetings/ai_minutes_screen.dart';
import '../../screens/meetings/create_meeting_screen.dart';
import '../../screens/meetings/meeting_consent_screen.dart';
import '../../screens/meetings/meeting_details_screen.dart';
import '../../screens/meetings/meeting_history_screen.dart';
import '../../screens/meetings/meeting_recording_screen.dart';
import '../../screens/meetings/processing_screen.dart';
import '../../screens/meetings/review_minutes_screen.dart';
import '../../screens/meetings/transcript_screen.dart';
import '../../screens/profile/edit_profile_screen.dart';
import '../../screens/search/search_screen.dart';
import '../../screens/shell/main_shell.dart';
import '../../screens/tasks/action_item_details_screen.dart';
import '../../widgets/state_views.dart';

/// Named routes used by [Navigator].
abstract final class AppRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';

  static const String home = '/home';
  static const String groups = '/groups';
  static const String meetings = '/meetings';
  static const String myTasks = '/tasks';
  static const String profile = '/profile';
  static const String editProfile = '/profile/edit';
  static const String search = '/search';

  static const String createGroup = '/groups/create';
  static const String groupDetails = '/group';
  static const String teamProgress = '/group/progress';

  static const String createMeeting = '/meetings/create';
  static const String meetingDetails = '/meeting';
  static const String meetingConsent = '/meeting/consent';
  static const String meetingRecording = '/meeting/recording';
  static const String meetingProcessing = '/meeting/processing';
  static const String meetingTranscript = '/meeting/transcript';
  static const String meetingMinutes = '/meeting/minutes';
  static const String meetingReview = '/meeting/review';
  static const String meetingHistory = '/meetings/history';

  static const String actionItemDetails = '/task';
}

/// Arguments for screens that only need identifiers.
class GroupRouteArgs {
  const GroupRouteArgs(this.groupId);

  final String groupId;
}

class MeetingRouteArgs {
  const MeetingRouteArgs({required this.meetingId, this.groupId});

  final String meetingId;
  final String? groupId;
}

/// Arguments passed between the consent → recording → processing flow so the
/// in-memory recording state does not have to be reloaded between screens.
class MeetingFlowArgs {
  const MeetingFlowArgs({required this.meeting, required this.group});

  final Meeting meeting;
  final Group group;
}

class ProcessingRouteArgs {
  const ProcessingRouteArgs({
    required this.meetingId,
    required this.groupId,
    this.localFilePath,
    this.durationSeconds = 0,
    this.transcriptText,
    this.retryAnalysisOnly = false,
  });

  final String meetingId;
  final String groupId;

  /// Device path of the completed recording (null when importing text).
  final String? localFilePath;
  final int durationSeconds;

  /// Pasted/edited transcript used when audio transcription is unavailable.
  final String? transcriptText;

  /// True when only the AI analysis should be re-run.
  final bool retryAnalysisOnly;
}

class CreateMeetingArgs {
  const CreateMeetingArgs({this.groupId});

  final String? groupId;
}

abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final Object? args = settings.arguments;
    switch (settings.name) {
      case AppRoutes.splash:
        return _page(const SplashScreen(), settings);
      case AppRoutes.onboarding:
        return _page(const OnboardingScreen(), settings);
      case AppRoutes.login:
        return _page(const LoginScreen(), settings);
      case AppRoutes.register:
        return _page(const RegisterScreen(), settings);
      case AppRoutes.forgotPassword:
        return _page(const ForgotPasswordScreen(), settings);

      case AppRoutes.home:
        return _page(
          const _AuthGate(child: MainShell(initialIndex: 0)),
          settings,
        );
      case AppRoutes.groups:
        return _page(
          const _AuthGate(child: MainShell(initialIndex: 1)),
          settings,
        );
      case AppRoutes.meetings:
        return _page(
          const _AuthGate(child: MainShell(initialIndex: 2)),
          settings,
        );
      case AppRoutes.myTasks:
        return _page(
          const _AuthGate(child: MainShell(initialIndex: 3)),
          settings,
        );
      case AppRoutes.profile:
        return _page(
          const _AuthGate(child: MainShell(initialIndex: 4)),
          settings,
        );

      case AppRoutes.createGroup:
        return _page(const _AuthGate(child: CreateGroupScreen()), settings);
      case AppRoutes.groupDetails:
        return _page(
          _AuthGate(
            child: GroupDetailsScreen(groupId: _groupArgs(args).groupId),
          ),
          settings,
        );
      case AppRoutes.teamProgress:
        return _page(
          _AuthGate(
            child: TeamProgressScreen(groupId: _groupArgs(args).groupId),
          ),
          settings,
        );
      case AppRoutes.createMeeting:
        return _page(
          _AuthGate(
            child: CreateMeetingScreen(
              initialGroupId: args is CreateMeetingArgs ? args.groupId : null,
            ),
          ),
          settings,
        );
      case AppRoutes.meetingDetails:
        return _page(
          _AuthGate(
            child: MeetingDetailsScreen(
              meetingId: _meetingArgs(args).meetingId,
              groupId: _meetingArgs(args).groupId,
            ),
          ),
          settings,
        );
      case AppRoutes.meetingConsent:
        return _page(
          _AuthGate(child: MeetingConsentScreen(args: _flowArgs(args))),
          settings,
        );
      case AppRoutes.meetingRecording:
        return _page(
          _AuthGate(child: MeetingRecordingScreen(args: _flowArgs(args))),
          settings,
        );
      case AppRoutes.meetingProcessing:
        return _page(
          _AuthGate(child: ProcessingScreen(args: _processingArgs(args))),
          settings,
        );
      case AppRoutes.meetingTranscript:
        return _page(
          _AuthGate(child: TranscriptScreen(args: _meetingArgs(args))),
          settings,
        );
      case AppRoutes.meetingMinutes:
        return _page(
          _AuthGate(child: AiMinutesScreen(args: _meetingArgs(args))),
          settings,
        );
      case AppRoutes.meetingReview:
        return _page(
          _AuthGate(child: ReviewMinutesScreen(args: _meetingArgs(args))),
          settings,
        );
      case AppRoutes.meetingHistory:
        return _page(const _AuthGate(child: MeetingHistoryScreen()), settings);
      case AppRoutes.actionItemDetails:
        return _page(
          _AuthGate(
            child: ActionItemDetailsScreen(itemId: args is String ? args : ''),
          ),
          settings,
        );
      case AppRoutes.search:
        return _page(const _AuthGate(child: SearchScreen()), settings);
      case AppRoutes.editProfile:
        return _page(const _AuthGate(child: EditProfileScreen()), settings);
      default:
        return _page(const _UnknownRouteScreen(), settings);
    }
  }

  static MaterialPageRoute<dynamic> _page(
    Widget child,
    RouteSettings settings,
  ) => MaterialPageRoute<dynamic>(builder: (_) => child, settings: settings);

  static GroupRouteArgs _groupArgs(Object? args) {
    if (args is GroupRouteArgs) return args;
    if (args is String) return GroupRouteArgs(args);
    throw ArgumentError('GroupRouteArgs are required for this route');
  }

  static MeetingRouteArgs _meetingArgs(Object? args) {
    if (args is MeetingRouteArgs) return args;
    if (args is String) return MeetingRouteArgs(meetingId: args);
    throw ArgumentError('MeetingRouteArgs are required for this route');
  }

  static MeetingFlowArgs _flowArgs(Object? args) {
    if (args is MeetingFlowArgs) return args;
    throw ArgumentError('MeetingFlowArgs are required for this route');
  }

  static ProcessingRouteArgs _processingArgs(Object? args) {
    if (args is ProcessingRouteArgs) return args;
    throw ArgumentError('ProcessingRouteArgs are required for this route');
  }
}

/// Keeps authenticated screens from being shown to a signed-out user (for
/// example after a sign-out while a route is still on the stack).
class _AuthGate extends StatelessWidget {
  const _AuthGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    switch (auth.status) {
      case AuthStatus.authenticated:
        return child;
      case AuthStatus.unknown:
        return const Scaffold(
          body: LoadingView(message: 'Restoring your session…'),
        );
      case AuthStatus.unauthenticated:
        return const LoginScreen();
    }
  }
}

class _UnknownRouteScreen extends StatelessWidget {
  const _UnknownRouteScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Not found')),
      body: const EmptyStateView(
        icon: Icons.explore_off_outlined,
        title: 'This page does not exist',
        message: 'The link may be outdated. Go back and try again.',
      ),
    );
  }
}
