import 'package:chat_bot_app/firebase_options.dart';
import 'package:chat_bot_app/provider/msg_provider.dart';
import 'package:chat_bot_app/screen/splash_screen.dart';
import 'package:chat_bot_app/services/memory_service.dart'; // ← NEW
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // ── Create MemoryService once so both the provider and the UI
  //    share the exact same instance ──────────────────────────────
  final memoryService = MemoryService();

  runApp(
    MultiProvider(
      providers: [
        // MemoryService must be registered FIRST so MessageProvider
        // can access it via the constructor parameter
        ChangeNotifierProvider<MemoryService>.value(value: memoryService),
        ChangeNotifierProvider<MessageProvider>(
          create: (_) => MessageProvider(memoryService: memoryService),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ThinkAI',
      theme: ThemeData.dark(),
      home: const SplashScreen(),
    );
  }
}