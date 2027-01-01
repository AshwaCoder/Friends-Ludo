import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'services/session_controller.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  final session = SessionController();
  await session.initialize();
  runApp(FriendsLudoApp(session: session));
}

class FriendsLudoApp extends StatelessWidget {
  final SessionController session;

  const FriendsLudoApp({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Friends Ludo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: HomeScreen(session: session),
    );
  }
}
