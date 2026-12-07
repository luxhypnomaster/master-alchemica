import 'package:flutter/material.dart';
import 'domain/attempt_controller.dart';
import 'ui/mirror_input_surface.dart';

export 'domain/attempt_controller.dart' show MirrorController;
export 'data/demo_sigil_file_store.dart' show DemoSigilFileStore;

/// Composition root constructs one MirrorController, one DemoSigilFileStore,
/// and supplies this layer to DemoComposition. No route or sibling dependency.
class MirrorScene extends StatelessWidget {
  const MirrorScene({super.key, required this.controller});
  final MirrorController controller;
  @override
  Widget build(BuildContext context) => MirrorInputSurface(controller: controller);
}
