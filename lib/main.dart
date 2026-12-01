import 'package:flutter/material.dart';
import 'controllers/hero5_controller.dart';
import 'theme/app_theme.dart';
import 'ui/connect_screen.dart';
import 'ui/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Hero5RemoteApp());
}

class Hero5RemoteApp extends StatefulWidget {
  const Hero5RemoteApp({super.key, this.controller});

  final Hero5Controller? controller;

  @override
  State<Hero5RemoteApp> createState() => _Hero5RemoteAppState();
}

class _Hero5RemoteAppState extends State<Hero5RemoteApp> {
  late final Hero5Controller _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? Hero5Controller();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Hero5 Remote',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildLight(),
          darkTheme: AppTheme.buildDark(),
          themeMode: _controller.themeMode,
          home: _controller.isConnected
              ? HomeShell(controller: _controller)
              : ConnectScreen(controller: _controller),
        );
      },
    );
  }
}
