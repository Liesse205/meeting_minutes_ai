import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'core/config/app_config.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'providers/action_item_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/group_provider.dart';
import 'providers/meeting_provider.dart';
import 'providers/processing_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/recording_controller.dart';
import 'providers/search_provider.dart';
import 'services/app_services.dart';

/// Root widget: composes the service graph, providers and router.
class MeetingMinutesApp extends StatelessWidget {
  const MeetingMinutesApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(services)..initialize(),
        ),
        ChangeNotifierProxyProvider<AuthProvider, ProfileProvider>(
          create: (_) => ProfileProvider(services),
          update: (_, AuthProvider auth, ProfileProvider? previous) {
            final ProfileProvider provider =
                previous ?? ProfileProvider(services);
            scheduleMicrotask(() => provider.syncUser(auth.user));
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, GroupProvider>(
          create: (_) => GroupProvider(services),
          update: (_, AuthProvider auth, GroupProvider? previous) {
            final GroupProvider provider = previous ?? GroupProvider(services);
            scheduleMicrotask(() => provider.syncUser(auth.user));
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, MeetingProvider>(
          create: (_) => MeetingProvider(services),
          update: (_, AuthProvider auth, MeetingProvider? previous) {
            final MeetingProvider provider =
                previous ?? MeetingProvider(services);
            scheduleMicrotask(() => provider.syncUser(auth.user));
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, ActionItemProvider>(
          create: (_) => ActionItemProvider(services),
          update: (_, AuthProvider auth, ActionItemProvider? previous) {
            final ActionItemProvider provider =
                previous ?? ActionItemProvider(services);
            scheduleMicrotask(() => provider.syncUser(auth.user));
            return provider;
          },
        ),
        ChangeNotifierProvider<SearchProvider>(
          create: (_) => SearchProvider(services),
        ),
        ChangeNotifierProvider<ProcessingProvider>(
          create: (_) => ProcessingProvider(services),
        ),
        ChangeNotifierProvider<RecordingController>(
          create: (_) => RecordingController(),
        ),
      ],
      child: MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}
