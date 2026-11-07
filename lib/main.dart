import 'package:flutter/material.dart';

import 'app.dart';
import 'core/theme/app_theme.dart';
import 'services/app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final AppServices services = await AppServices.boot();
    await services.notifications.initialize();
    runApp(MeetingMinutesApp(services: services));
  } catch (error) {
    // A boot failure is almost always a misconfigured backend, so show the real
    // error instead of a blank screen.
    runApp(_BootFailureApp(error: error));
  }
}

class _BootFailureApp extends StatelessWidget {
  const _BootFailureApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  size: 40,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 16),
                Text(
                  'Meeting Minutes AI could not start',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Check the Firebase configuration and restart the app. '
                  'The details below are shown to help you fix the setup.',
                ),
                const SizedBox(height: 16),
                SelectableText(
                  error.toString(),
                  style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
