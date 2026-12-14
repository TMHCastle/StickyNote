import 'package:flutter/material.dart';

import 'pages/floating_overlay.dart';
import 'utils/app_strings.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (ctx) => AppStrings.get(ctx, 'title'),
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'SourceHanSans',
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/': (_) => const FloatingOverlay(),
      },
    );
  }
}
