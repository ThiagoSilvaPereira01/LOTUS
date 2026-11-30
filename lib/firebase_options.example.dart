import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// Template for `lib/firebase_options.dart`.
/// Run `flutterfire configure` inside `LOTUS/` to generate your real file.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
        appId: '1:000000000000:web:placeholder',
        messagingSenderId: '000000000000',
        projectId: 'your-firebase-project-id',
      );
}
