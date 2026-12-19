import 'package:flutter/material.dart';

import 'screens/jannati_3d_screen.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Mount Flutter immediately. Waiting for browser storage before runApp()
  // leaves the Pages document visibly white while SharedPreferences starts.
  runApp(const JannatiProductionScenePreviewApp());
}

/// Direct visual harness for the real production garden scene.
/// This intentionally uses the default prototypeMode=false path.
class JannatiProductionScenePreviewApp extends StatefulWidget {
  const JannatiProductionScenePreviewApp({super.key});

  @override
  State<JannatiProductionScenePreviewApp> createState() =>
      _JannatiProductionScenePreviewAppState();
}

class _JannatiProductionScenePreviewAppState
    extends State<JannatiProductionScenePreviewApp> {
  late final Future<void> _storageReady;

  @override
  void initState() {
    super.initState();
    _storageReady = StorageService().init().timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        debugPrint(
          '⚠️ preview storage initialization timed out; '
          'continuing with the production scene',
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'جنتي — المشهد الإنتاجي',
      debugShowCheckedModeBanner: false,
      home: FutureBuilder<void>(
        future: _storageReady,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              backgroundColor: Color(0xFF071B12),
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFFFFD700)),
                    SizedBox(height: 16),
                    Text(
                      '🌿 جارٍ تجهيز جنتك...',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontSize: 18,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          final terrainPreview = Uri.base.queryParameters['terrain'] == '1';
          return Jannati3DScreen(prototypeMode: terrainPreview);
        },
      ),
    );
  }
}
