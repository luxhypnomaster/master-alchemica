import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../core/contracts.dart';
import 'clip_catalog.dart';
import 'presence_controller.dart';
import 'video_clip_player.dart';

/// Loads only a bundled manifest; absent art is a normal empty catalog.
Future<ClipCatalog> loadPresenceCatalog({AssetBundle? bundle}) async {
  try {
    return ClipCatalog.fromJson(await (bundle ?? rootBundle)
        .loadString('assets/presence/manifest.json'));
  } catch (_) {
    return ClipCatalog.empty();
  }
}

/// One controller and one player are created by CORE composition.
/// This widget owns neither. It never accepts input or changes scene.
class PresenceLayer extends StatelessWidget {
  const PresenceLayer({super.key, required this.controller,
    required this.player, required this.phase});
  final PresenceController controller;
  final VideoClipPlayer player;
  final ScenePhase phase;

  @override
  Widget build(BuildContext context) {
    if (phase != ScenePhase.opening && phase != ScenePhase.workspace) {
      return const SizedBox.expand();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, player]),
          builder: (_, _) {
            final still = controller.stillAsset;
            final video = player.visibleController;
            return Stack(fit: StackFit.expand, children: [
              if (still != null)
                Image.asset(still, fit: BoxFit.contain,
                  alignment: Alignment.center,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.expand()),
              if (video != null && video.value.isInitialized)
                Center(child: FittedBox(fit: BoxFit.contain,
                  child: SizedBox(width: video.value.size.width,
                    height: video.value.size.height, child: VideoPlayer(video)))),
              if (controller.isSynthetic && still != null)
                const Align(alignment: Alignment.bottomCenter,
                  child: Text('DEMO — синтетическая графика')),
            ]);
          },
        ),
      ),
    );
  }
}
