import 'package:flutter/material.dart';
import 'demo_composition.dart';
import 'demo_shell.dart';

class DemoApp extends StatelessWidget {
  const DemoApp({super.key, this.composition});
  final DemoComposition? composition;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Master Alchemist PRO',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: DemoShell(composition: composition),
  );
}
