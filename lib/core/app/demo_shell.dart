import 'package:flutter/material.dart';
import '../contracts.dart';
import '../layout/viewport_layout.dart';
import '../scene/scene_controller.dart';
import '../workspace/demo_workspace.dart';
import 'demo_composition.dart';

class DemoShell extends StatefulWidget {
  const DemoShell({super.key, this.composition});
  final DemoComposition? composition;
  @override
  State<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<DemoShell> with WidgetsBindingObserver {
  late final DemoComposition _parts;
  late final SceneController _scene;
  DemoViewport? _queued;
  bool _layoutPending = false;
  bool _disposing = false;

  @override
  void initState() {
    super.initState();
    _parts = widget.composition ?? DemoComposition.baseline();
    _scene = SceneController(clock: _parts.clock, mirror: _parts.mirror,
        presence: _parts.presence, store: _parts.store,
        config: _parts.mirrorConfig, onChanged: () {
      if (mounted && !_disposing) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _scene.resume();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scene.resume();
    } else {
      _scene.suspend();
    }
  }

  void _scheduleViewport(DemoViewport view) {
    _queued = view;
    if (_layoutPending) return;
    _layoutPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutPending = false;
      if (!mounted || _disposing) return;
      final next = _queued;
      if (next != null) _scene.setViewport(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final view = viewportFor(constraints, media);
          _scheduleViewport(view);
          final old = _scene.viewport;
          final currentGeometry = old != null && old.sameGeometry(view);
          // Hide stale geometry immediately, before the post-frame invalidation.
          final geometryUnsafe = !currentGeometry &&
              (_scene.phase == ScenePhase.input ||
               _scene.phase == ScenePhase.opening ||
               _scene.phase == ScenePhase.refog);
          final phase = _scene.active && !geometryUnsafe
              ? _scene.phase : ScenePhase.locked;
          final mirrorVisible = phase == ScenePhase.locked ||
              phase == ScenePhase.input || phase == ScenePhase.refog;
          return Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF080809)),
            if (mirrorVisible)
              IgnorePointer(
                ignoring: !_scene.inputEnabled || !currentGeometry,
                child: ExcludeSemantics(
                  excluding: !_scene.active || geometryUnsafe,
                  child: _parts.mirrorLayer(context),
                ),
              )
            else if (phase == ScenePhase.opening ||
                (phase == ScenePhase.workspace &&
                 _scene.resolution == OpeningResolution.completed))
              IgnorePointer(child: _parts.presenceLayer(context, phase)),
            if (phase == ScenePhase.workspace)
              Listener(
                onPointerDown: (_) => _scene.noteInteraction(),
                child: DemoWorkspace(
                  expanded: view.expanded,
                  fallback: _scene.resolution != OpeningResolution.completed,
                  onRelock: () =>
                      _scene.relock(const Relock(RelockReason.explicit)),
                ),
              ),
            // Neutral synthetic background/mark, not the approved artwork.
            Positioned(
              top: 0, left: 0, right: 0, height: view.header.height,
              child: AbsorbPointer(child: ColoredBox(
                color: const Color(0xFF080809),
                child: Center(child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Semantics(
                    label: 'Демонстрационная версия',
                    child: const Text('DEMO  ·  Master Alchemist PRO'),
                  ),
                )),
              )),
            ),
            if (!_scene.active || geometryUnsafe)
              const Positioned.fill(child: AbsorbPointer(
                child: ColoredBox(
                  color: Color(0xFF080809),
                  child: Center(child: Text('DEMO — заблокировано')),
                ),
              )),
          ]);
        }),
      ),
    );
  }

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    _scene.dispose();
    super.dispose();
  }
}
