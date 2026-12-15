import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const TenayeApp());
}

class TenayeApp extends StatelessWidget {
  const TenayeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text('Ask about yourself'),
        ),
      ),
    );
  }
}