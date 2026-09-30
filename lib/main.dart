import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'data/camera_repository.dart';
import 'location/drive_service.dart';
import 'location/drive_state.dart';
import 'location/location_task.dart';
import 'settings/app_settings.dart';
import 'ui/drive_screen.dart';
import 'ui/theme.dart';

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(LocationTaskHandler());
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  applySystemOverlay(light: false);
  runApp(const RoadGuardApp());
}

class RoadGuardApp extends StatefulWidget {
  const RoadGuardApp({super.key});

  @override
  State<RoadGuardApp> createState() => _RoadGuardAppState();
}

class _RoadGuardAppState extends State<RoadGuardApp> with WidgetsBindingObserver {
  late final DriveState _state;
  late final SettingsStore _settings;
  late final CameraRepository _repo;
  late final DriveService _service;
  Brightness _platform = Brightness.dark;

  @override
  void initState() {
    super.initState();
    _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    WidgetsBinding.instance.addObserver(this);
    _state = DriveState();
    _settings = SettingsStore();
    _repo = CameraRepository();
    _service = DriveService(
      state: _state,
      repository: _repo,
      settings: _settings,
      startCallback: startCallback,
    );
    FlutterForegroundTask.addTaskDataCallback(_service.onTaskData);
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _service.onLifecycle(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FlutterForegroundTask.removeTaskDataCallback(_service.onTaskData);
    _service.stop();
    _state.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final light = appearanceIsLight(_settings.value.themeMode, _platform);
        applySystemOverlay(light: light);
        return MaterialApp(
          title: 'RoadguardTW',
          debugShowCheckedModeBanner: false,
          theme: rgTheme(light: light),
          home: WithForegroundTask(child: DriveScreen(service: _service)),
        );
      },
    );
  }
}
