import 'package:material_ui/material_ui.dart';

/// Root widget of Coffee Diary.
///
/// M0 placeholder: theme, localization, router and settings are wired in M1.
class CoffeeDiaryApp extends StatelessWidget {
  const CoffeeDiaryApp({super.key});

  static const String appName = 'Coffee Diary';

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: appName,
      home: Scaffold(body: Center(child: Text(appName))),
    );
  }
}
