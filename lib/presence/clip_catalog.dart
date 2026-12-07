import 'dart:convert';
import '../core/contracts.dart';

enum ClipKind { opening, idle, longIdle }

final class ClipVariant {
  const ClipVariant({required this.orientation, required this.asset,
    required this.startStill, required this.endStill,
    required this.width, required this.height});
  final String orientation, asset, startStill, endStill;
  final int width, height;

  static ClipVariant? parse(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final orientation = raw['orientation'];
    final asset = raw['assetPath'];
    final start = raw['startStill'];
    final end = raw['endStill'];
    final width = raw['width'], height = raw['height'];
    if (orientation is! String ||
        !const ['portrait', 'landscape', 'any'].contains(orientation) ||
        !_asset(asset, '.mp4') || !_still(start) || !_still(end) ||
        width is! int || height is! int || width <= 0 || height <= 0) {
      return null;
    }
    return ClipVariant(orientation: orientation, asset: asset as String,
        startStill: start as String, endStill: end as String,
        width: width, height: height);
  }

  static bool _asset(Object? value, String suffix) =>
      value is String && value.startsWith('assets/presence/') &&
      value.endsWith(suffix) &&
      RegExp(r'^assets/presence/[A-Za-z0-9_/-]+\.[a-z0-9]+$').hasMatch(value) &&
      !value.contains('//');
  static bool _still(Object? value) =>
      _asset(value, '.png') || _asset(value, '.webp');
}

final class PresenceClip {
  PresenceClip({required this.id, required this.kind, required this.duration,
    required this.cooldown, required this.weight, required this.synthetic,
    required Iterable<ClipVariant> variants})
      : variants = List.unmodifiable(variants);
  final String id;
  final ClipKind kind;
  final Duration duration, cooldown;
  final int weight;
  final bool synthetic;
  final List<ClipVariant> variants;

  ClipVariant? forViewport(DemoViewport viewport) {
    final name = viewport.orientation.name;
    for (final v in variants) {
      if (v.orientation == name) return v;
    }
    for (final v in variants) {
      if (v.orientation == 'any') return v;
    }
    return null;
  }

  static PresenceClip? parse(Object? raw) {
    if (raw is! Map<String, dynamic> || raw['enabled'] != true) return null;
    final id = raw['clipId'], kindName = raw['kind'];
    final weight = raw['weight'], duration = raw['durationMs'];
    final cooldown = raw['cooldownMs'], variants = raw['variants'];
    final approval = raw['approval'];
    if (id is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) ||
        weight is! int || weight < 1 || weight > 10000 ||
        duration is! int || duration < 1000 || duration > 6000 ||
        cooldown is! int || cooldown < 0 || cooldown > 3600000 ||
        variants is! List || variants.isEmpty ||
        !const ['approved', 'synthetic'].contains(approval)) return null;
    ClipKind? kind;
    for (final candidate in ClipKind.values) {
      if (candidate.name == kindName) kind = candidate;
    }
    if (kind == null) return null;
    if (kind == ClipKind.idle ? (duration < 2000 || duration > 5000) : duration < 3000) {
      return null;
    }
    final parsed = <ClipVariant>[];
    final seen = <String>{};
    for (final item in variants) {
      final v = ClipVariant.parse(item);
      if (v == null || !seen.add(v.orientation)) return null;
      if (kind != ClipKind.opening && v.startStill != v.endStill) return null;
      parsed.add(v);
    }
    return PresenceClip(id: id, kind: kind, duration: Duration(milliseconds: duration),
        cooldown: Duration(milliseconds: cooldown), weight: weight,
        synthetic: approval == 'synthetic', variants: parsed);
  }
}

/// Local build-time manifest only. Bad optional records are omitted.
/// Multiple enabled openings are ambiguous: no opening is selected.
final class ClipCatalog {
  ClipCatalog(Iterable<PresenceClip> clips) : clips = List.unmodifiable(clips);
  factory ClipCatalog.empty() => ClipCatalog(const []);
  final List<PresenceClip> clips;

  factory ClipCatalog.fromJson(String text) {
    try {
      final raw = jsonDecode(text);
      if (raw is! Map<String, dynamic> || raw['schemaVersion'] != 1 ||
          raw['clips'] is! List) return ClipCatalog.empty();
      final parsed = <PresenceClip>[];
      final ids = <String>{}, duplicates = <String>{};
      for (final entry in raw['clips'] as List) {
        if (entry is Map && entry['clipId'] is String) {
          final id = entry['clipId'] as String;
          if (!ids.add(id)) duplicates.add(id);
        }
        final clip = PresenceClip.parse(entry);
        if (clip != null) parsed.add(clip);
      }
      return ClipCatalog(parsed.where((c) => !duplicates.contains(c.id)));
    } catch (_) {
      return ClipCatalog.empty();
    }
  }

  PresenceClip? opening(DemoViewport viewport) {
    final eligible = clips.where((c) =>
        c.kind == ClipKind.opening && c.forViewport(viewport) != null);
    return eligible.length == 1 ? eligible.single : null;
  }
}
