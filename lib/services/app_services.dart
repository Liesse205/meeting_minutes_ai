import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/utils/app_log.dart';
import 'action_item_service.dart';
import 'ai/cloud_ai_service.dart';
import 'ai/local_heuristic_ai_service.dart';
import 'ai/meeting_ai_service.dart';
import 'auth/auth_service.dart';
import 'auth/firebase_auth_service.dart';
import 'auth/local_auth_service.dart';
import 'data/app_data_store.dart';
import 'data/firestore_data_store.dart';
import 'data/memory_data_store.dart';
import 'data/store_query.dart';
import 'demo/demo_seed.dart';
import 'group_service.dart';
import 'meeting_service.dart';
import 'minutes_pdf_service.dart';
import 'notification_service.dart';
import 'search_service.dart';
import 'storage_service.dart';
import 'transcript_service.dart';
import 'user_service.dart';

/// Composition root: wires the concrete backend (Firebase or sandbox) into the
/// service objects the providers use.
class AppServices {
  AppServices({
    required this.dataStore,
    required this.auth,
    required this.users,
    required this.groups,
    required this.meetings,
    required this.actionItems,
    required this.transcripts,
    required this.ai,
    required this.audioStorage,
    required this.search,
    required this.pdf,
    required this.notifications,
    required this.isSandbox,
    this.bootMessage,
  });

  final AppDataStore dataStore;
  final AuthService auth;
  final UserService users;
  final GroupService groups;
  final MeetingService meetings;
  final ActionItemService actionItems;
  final TranscriptService transcripts;
  final MeetingAiService ai;
  final AudioStorageService audioStorage;
  final SearchService search;
  final MinutesPdfService pdf;
  final NotificationService notifications;

  /// True when running on the on-device sandbox instead of Firebase.
  final bool isSandbox;

  /// Explaination shown once when Firebase could not be used.
  final String? bootMessage;

  static Future<AppServices> boot() async {
    AppConfig.logConfiguration();
    String? bootMessage;
    bool useFirebase = !AppConfig.forceLocalBackend;

    if (useFirebase) {
      try {
        if (Firebase.apps.isEmpty) {
          if (AppConfig.hasFirebaseCredentials) {
            await Firebase.initializeApp(
              options: FirebaseOptions(
                apiKey: AppConfig.firebaseApiKey,
                appId: AppConfig.firebaseAppId,
                messagingSenderId: AppConfig.firebaseMessagingSenderId,
                projectId: AppConfig.firebaseProjectId,
                storageBucket: AppConfig.firebaseStorageBucket.isEmpty
                    ? null
                    : AppConfig.firebaseStorageBucket,
              ),
            );
          } else {
            // Falls back to android/app/google-services.json if present.
            await Firebase.initializeApp();
          }
        }
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        );
      } catch (error) {
        AppLog.e('Firebase initialisation failed — using sandbox', error);
        useFirebase = false;
        bootMessage =
            'Firebase is not configured for this build, so the app is running in the '
            'offline sandbox. Add your Firebase credentials (README → Firebase setup) '
            'and rebuild to use the cloud backend.';
      }
    }

    if (useFirebase) {
      final FirestoreDataStore store = FirestoreDataStore();
      final UserService users = UserService(store);
      return AppServices(
        dataStore: store,
        auth: FirebaseAuthService(),
        users: users,
        groups: GroupService(
          store,
          users,
          functions: FirebaseFunctions.instanceFor(
            region: AppConfig.functionsRegion,
          ),
        ),
        meetings: MeetingService(store),
        actionItems: ActionItemService(store),
        transcripts: TranscriptService(store),
        ai: CloudAiService(),
        audioStorage: FirebaseAudioStorage(),
        search: SearchService(store),
        pdf: MinutesPdfService(),
        notifications: NotificationService(),
        isSandbox: false,
      );
    }

    // ----------------------------------------------------------- sandbox mode
    final MemoryDataStore store = MemoryDataStore();
    await store.load();
    final bool hasData = (await store.getQuery(
      const StoreQuery('users').take(1),
    )).isNotEmpty;
    if (!hasData) {
      await DemoSeed.seedIfNeeded(store);
    }
    final LocalAuthService auth = LocalAuthService(store: store);
    await auth.initialize();
    final UserService users = UserService(store);
    return AppServices(
      dataStore: store,
      auth: auth,
      users: users,
      groups: GroupService(store, users),
      meetings: MeetingService(store),
      actionItems: ActionItemService(store),
      transcripts: TranscriptService(store),
      ai: const LocalHeuristicAiService(),
      audioStorage: LocalAudioStorage(),
      search: SearchService(store),
      pdf: MinutesPdfService(),
      notifications: NotificationService(),
      isSandbox: true,
      bootMessage: bootMessage,
    );
  }

  /// Sandbox-only helper used by Settings → "Reset sample workspace".
  Future<void> resetSandbox() async {
    if (dataStore is! MemoryDataStore) return;
    final MemoryDataStore store = dataStore as MemoryDataStore;
    await store.clear();
    await DemoSeed.seedIfNeeded(store);
    await auth.signOut();
  }

  /// Debug helper for the profile screen.
  String get backendLabel => isSandbox
      ? 'Offline sandbox'
      : 'Firebase (${AppConfig.firebaseProjectId})';

  IconData get backendIcon =>
      isSandbox ? Icons.cloud_off_outlined : Icons.cloud_done_outlined;
}
