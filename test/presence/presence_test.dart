import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import '../../lib/core/contracts.dart';
import '../../lib/presence/clip_catalog.dart';
import '../../lib/presence/clip_player.dart';
import '../../lib/presence/presence_controller.dart';

const fog = 'assets/presence/stills/fog.png';
const neutral = 'assets/presence/stills/neutral.png';
const view = DemoViewport(width: 400, height: 800,
  safeInsets: ViewportInsets(0, 0, 0, 0),
  header: ViewportRect(0, 0, 400, 40), footer: ViewportRect(0, 760, 400, 40),
  orientation: ViewportOrientation.portrait, textScale: 1,
  reducedMotion: false, geometryRevision: 1);

Map<String, dynamic> record(String id, String kind, {
    String orientation = 'portrait', String? asset, String? start}) => {
  'clipId': id, 'kind': kind, 'enabled': true, 'approval': 'synthetic',
  'weight': 1, 'durationMs': 4000, 'cooldownMs': 0,
  'variants': <Map<String, dynamic>>[{
    'orientation': orientation, 'assetPath': asset ?? 'assets/presence/$id.mp4',
    'startStill': start ?? (kind == 'opening' ? fog : neutral),
    'endStill': neutral, 'width': 720, 'height': 1280,
  }],
};

ClipCatalog catalog(List<Map<String, dynamic>> records) =>
    ClipCatalog.fromJson(jsonEncode({'schemaVersion': 1, 'clips': records}));

final class _Task implements CancelHandle {
  _Task(this.due, this.callback);
  final Duration due;
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

final class _Clock implements DemoClock {
  Duration time = Duration.zero;
  final List<_Task> tasks = [];
  List<_Task> get live => tasks.where((t) => !t.cancelled).toList()
      ..sort((a,b) => a.due.compareTo(b.due));
  @override
  Duration now() => time;
  @override
  CancelHandle schedule(Duration delay, void Function() callback) {
    final t = _Task(time + delay, callback);
    tasks.add(t);
    return t;
  }
  void next() {
    final t = live.first;
    time = t.due;
    t.cancelled = true;
    t.callback();
  }
}

final class _Player implements ClipPlayerPort {
  final List<ClipVariant> plays = [];
  final List<Completer<PlaybackResult>> results = [];
  bool stillOk = true;
  int stops = 0;
  bool disposed = false;
  @override
  Future<bool> verifyStill(String asset) async => stillOk;
  @override
  Future<PlaybackResult> play(ClipVariant v) {
    plays.add(v);
    final c = Completer<PlaybackResult>();
    results.add(c);
    return c.future;
  }
  void finish(PlaybackResult result) => results.last.complete(result);
  @override
  void stop() { stops++; } // deliberately leave late completion possible
  @override
  void dispose() { disposed = true; }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

final class _Rig {
  _Rig(List<Map<String, dynamic>> records) {
    controller = PresenceController(catalog: catalog(records),
        player: player, random: Random(4));
    controller.bind(events.add, clock);
    context();
  }
  final clock = _Clock();
  final player = _Player();
  final events = <OpeningFinished>[];
  late final PresenceController controller;
  void context({int epoch = 1, bool visible = true, bool reduced = false,
    PresenceActivityMode mode = PresenceActivityMode.hidden,
    Duration? interaction, DemoViewport viewport = view}) {
    controller.updateContext(PresenceContext(epoch,
      visible ? PresenceVisibility.visible : PresenceVisibility.hidden,
      mode, reduced, interaction ?? clock.now(), viewport));
  }
  Future<void> open({int epoch = 1, int attempt = 1, bool reduced = false}) async {
    controller.requestOpening(OpeningRequest(epoch, attempt, reduced));
    await flush();
  }
  Future<void> reveal() async {
    await open();
    player.finish(PlaybackResult.completed);
    await flush();
    context(mode: PresenceActivityMode.idleHome);
  }
  void close() => controller.dispose();
}

void main() {
  test('PRE-T01 malformed, duplicates, unsafe paths and unsupported schema', () {
    expect(ClipCatalog.fromJson('{').clips, isEmpty);
    expect(ClipCatalog.fromJson('{"schemaVersion":2,"clips":[]}').clips, isEmpty);
    final c = catalog([
      record('open', 'opening'), record('dup', 'idle'), record('dup', 'idle'),
      record('bad', 'idle', asset: 'assets/presence/../bad.mp4'),
      record('mismatch', 'idle', start: fog),
      record('valid', 'idle'),
    ]);
    expect(c.clips.map((x) => x.id), ['open', 'valid']);
    expect(c.opening(view)?.id, 'open');
    expect(catalog([record('a', 'opening'), record('b', 'opening')]).opening(view), isNull);
  });
  test('PRE-T01 exact orientation then any; no unapproved asset', () {
    final entry = record('open', 'opening', orientation: 'any');
    final variants = entry['variants'] as List;
    variants.add(<String, dynamic>{...((variants.first as Map).cast<String,dynamic>()),
      'orientation': 'portrait'});
    final rejected = record('draft', 'idle')..['approval'] = 'draft';
    final c = catalog([entry, rejected]);
    expect(c.clips.length, 1);
    expect(c.opening(view)?.forViewport(view)?.orientation, 'portrait');
  });
  test('PRE-T02 completion only after real port result, duplicate ignored', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    await r.open();
    expect(r.events, isEmpty);
    expect(r.controller.stillAsset, fog);
    await r.open();
    expect(r.player.plays.length, 1);
    r.player.finish(PlaybackResult.completed);
    await flush();
    expect(r.events.single.outcome, OpeningOutcome.completed);
    expect(r.events.single.epoch, 1);
    expect(r.events.single.attemptId, 1);
    expect(r.controller.stillAsset, neutral);
    await r.open();
    expect(r.events.length, 1);
  });
  test('PRE-T03 empty catalog immediately unavailable, no media or reveal', () async {
    final r = _Rig([]);
    addTearDown(r.close);
    await r.open();
    expect(r.events.single.outcome, OpeningOutcome.unavailable);
    expect(r.player.plays, isEmpty);
    expect(r.controller.isRevealed, isFalse);
    r.context(visible: false);
    expect(r.clock.live, isEmpty);
  });
  test('PRE-T03 missing handoff frame is unavailable', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    r.player.stillOk = false;
    await r.open();
    expect(r.events.single.outcome, OpeningOutcome.unavailable);
    expect(r.player.plays, isEmpty);
  });
  test('PRE-T03 playback failure does not reveal', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    await r.open();
    r.player.finish(PlaybackResult.failed);
    await flush();
    expect(r.events.single.outcome, OpeningOutcome.failed);
    expect(r.controller.isRevealed, isFalse);
  });
  test('PRE-T04 cancel and stale completion after epoch change', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    await r.open();
    r.controller.cancelOpening(1, RelockReason.background);
    r.controller.deactivate(1);
    r.context(epoch: 2, visible: false);
    r.player.finish(PlaybackResult.completed);
    await flush();
    expect(r.events.single.outcome, OpeningOutcome.cancelled);
    expect(r.controller.isRevealed, isFalse);
    await r.open(epoch: 1);
    expect(r.player.plays.length, 1);
  });
  test('PRE-T04 geometry change during opening cancels', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    await r.open();
    r.context(viewport: view.withRevision(2));
    expect(r.events.single.outcome, OpeningOutcome.cancelled);
    r.player.finish(PlaybackResult.completed);
    await flush();
    expect(r.events.length, 1);
  });
  test('PRE-T06 hidden visibility or workspace activity never starts opening', () async {
    final r = _Rig([record('open', 'opening')]);
    addTearDown(r.close);
    r.context(visible: false);
    await r.open();
    r.context(mode: PresenceActivityMode.idleHome);
    await r.open();
    expect(r.events, isEmpty);
    expect(r.player.plays, isEmpty);
  });
  test('PRE-T07 deterministic clock, single timer, cooldown and no repeats', () async {
    final r = _Rig([record('open', 'opening'), record('a', 'idle'), record('b', 'idle')]);
    addTearDown(r.close);
    await r.reveal();
    expect(r.clock.live.length, 1);
    r.clock.next();
    expect(r.clock.now().inSeconds, inInclusiveRange(30,75));
    final first = r.player.plays.last.asset;
    r.player.finish(PlaybackResult.completed);
    await flush();
    final previous = r.clock.now();
    r.clock.next();
    expect((r.clock.now()-previous).inSeconds, inInclusiveRange(45,120));
    expect(r.player.plays.last.asset, isNot(first));
  });
  test('PRE-T07 long idle only after 180 s', () async {
    final r = _Rig([record('open', 'opening'), record('playful', 'longIdle')]);
    addTearDown(r.close);
    await r.reveal();
    r.clock.next();
    expect(r.clock.now().inSeconds, greaterThanOrEqualTo(180));
    expect(r.player.plays.last.asset, contains('playful'));
  });
  test('PRE-T08 user action interrupts idle; active work has no timer', () async {
    final r = _Rig([record('open','opening'), record('a','idle')]);
    addTearDown(r.close);
    await r.reveal();
    r.clock.next();
    expect(r.controller.isIdlePlaying, isTrue);
    r.context(mode: PresenceActivityMode.activeWork);
    expect(r.controller.isIdlePlaying, isFalse);
    expect(r.clock.live, isEmpty);
    r.player.finish(PlaybackResult.completed);
    await flush();
    expect(r.clock.live, isEmpty);
    r.context(mode: PresenceActivityMode.idleHome);
    expect(r.clock.live.length, 1);
  });
  test('PRE-T09 idle timeout quarantines failed optional clip', () async {
    final r = _Rig([record('open','opening'), record('a','idle')]);
    addTearDown(r.close);
    await r.reveal();
    r.clock.next(); // start idle
    r.clock.next(); // idle watchdog
    expect(r.controller.isIdlePlaying, isFalse);
    expect(r.clock.live, isEmpty);
    r.player.finish(PlaybackResult.completed);
    await flush();
    expect(r.clock.live, isEmpty);
  });
  test('PRE-T07 100 epochs leave no orphan timers', () async {
    final r = _Rig([record('open','opening'), record('a','idle')]);
    addTearDown(r.close);
    for (var epoch=1; epoch<=100; epoch++) {
      r.context(epoch: epoch);
      await r.open(epoch: epoch);
      r.player.finish(PlaybackResult.completed);
      await flush();
      r.context(epoch: epoch, mode: PresenceActivityMode.idleHome);
      expect(r.clock.live.length, 1);
      r.controller.deactivate(epoch);
      expect(r.clock.live, isEmpty);
    }
    expect(r.events.length, 100);
  });
  test('synthetic idle remains labelled with approved opening', () async {
    final opening = record('open','opening')..['approval'] = 'approved';
    final r = _Rig([opening, record('demo','idle')]);
    addTearDown(r.close);
    await r.reveal();
    expect(r.controller.isSynthetic, isFalse);
    r.clock.next();
    expect(r.controller.isSynthetic, isTrue);
    r.context(mode: PresenceActivityMode.activeWork);
    expect(r.controller.isSynthetic, isFalse);
  });
  test('PRE-T13 reduced motion uses verified end still without playback or idle', () async {
    final r = _Rig([record('open','opening'), record('a','idle')]);
    addTearDown(r.close);
    r.context(reduced: true);
    await r.open(reduced: true);
    expect(r.events.single.outcome, OpeningOutcome.completed);
    expect(r.player.plays, isEmpty);
    expect(r.controller.stillAsset, neutral);
    r.context(reduced: true, mode: PresenceActivityMode.idleHome);
    expect(r.clock.live, isEmpty);
  });
}
