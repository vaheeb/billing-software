import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/theme.dart';
import 'app/router.dart';

void main() {
  runApp(const ProviderScope(child: VybixApp()));
}

class VybixApp extends ConsumerWidget {
  const VybixApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'SmartInvoice',
      debugShowCheckedModeBanner: false,
      theme: VybixTheme.light,
      darkTheme: VybixTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
