import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../gym/muscles.dart';

/// A realistic 3D anatomy figure (157 individual muscles) with the muscles you
/// trained tinted red.
///
/// The model is Innerscene's "Full-body muscular system, superficial layer"
/// (public domain, CC0), reworked so each muscle group has its own material
/// and the textures are neutral clay grey. Rendered with Google's
/// model-viewer; drag to turn it.
class AnatomyModel extends StatefulWidget {
  const AnatomyModel({
    super.key,
    this.intensity = const {},
    this.colors,
    required this.back,
    this.onMuscleTap,
  });

  /// 0..1 per muscle group: 1 for main muscles, 0.5 for muscles that helped.
  /// Shown in red. Ignored when [colors] is given.
  final Map<MuscleGroup, double> intensity;

  /// An exact colour for every muscle group (the recovery map). Groups left
  /// out stay clay grey.
  final Map<MuscleGroup, Color>? colors;

  /// Called with the muscle group under a tap (not a drag).
  final ValueChanged<MuscleGroup>? onMuscleTap;

  /// Show the back of the body.
  final bool back;

  @override
  State<AnatomyModel> createState() => _AnatomyModelState();
}

class _AnatomyModelState extends State<AnatomyModel> {
  WebViewController? _web;

  /// Runs inside the viewer's page. Tints are queued until the model loads.
  static const _js = r'''
const plumb = { pending: null };
function plumbViewer() { return document.querySelector('model-viewer'); }
function plumbApply() {
  const mv = plumbViewer();
  if (!mv || !mv.model || !plumb.pending) return;
  for (const m of mv.model.materials) {
    if (!m.name.startsWith('group:')) continue;
    const c = plumb.pending[m.name.substring(6)] || [1, 1, 1, 1];
    m.pbrMetallicRoughness.setBaseColorFactor(c);
  }
}
function plumbTint(map) { plumb.pending = map; plumbApply(); }
function plumbFace(back) {
  const mv = plumbViewer();
  if (mv) mv.cameraOrbit = (back ? '180deg' : '0deg') + ' 82deg 100%';
}
(function wait() {
  const mv = plumbViewer();
  if (!mv) { setTimeout(wait, 50); return; }
  // Tell the app the model is ready, so it sends the current colours.
  const ready = () => { plumbApply(); if (window.PlumbReady) PlumbReady.postMessage('loaded'); };
  if (mv.loaded) ready(); else mv.addEventListener('load', ready);
  // A tap (not a drag) on a muscle reports its group to the app.
  let down = null;
  mv.addEventListener('pointerdown', (e) => { down = [e.clientX, e.clientY]; });
  mv.addEventListener('pointerup', (e) => {
    if (!down) return;
    const dx = e.clientX - down[0], dy = e.clientY - down[1];
    down = null;
    if (dx * dx + dy * dy > 100 || !window.PlumbTap || !mv.materialFromPoint) return;
    const m = mv.materialFromPoint(e.clientX, e.clientY);
    if (m && m.name.startsWith('group:')) PlumbTap.postMessage(m.name.substring(6));
  });
})();
''';

  @override
  void didUpdateWidget(AnatomyModel old) {
    super.didUpdateWidget(old);
    if (!_sameMap(old.intensity, widget.intensity) || !_sameMap(old.colors, widget.colors)) {
      _tint();
    }
    if (old.back != widget.back) {
      _web?.runJavaScript('plumbFace(${widget.back})');
    }
  }

  static bool _sameMap<T>(Map<MuscleGroup, T>? a, Map<MuscleGroup, T>? b) {
    if (a == null || b == null) return a == b;
    return a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
  }

  /// Colours as glTF base colour factors (they multiply the grey texture).
  static List<double> _factor(Color c) => [c.r, c.g, c.b, 1];

  static const _main = Color.fromARGB(255, 255, 36, 23);
  static const _helper = Color.fromARGB(255, 255, 158, 133);

  void _tint() {
    final colors =
        widget.colors ??
        {
          for (final e in widget.intensity.entries)
            if (e.value > 0) e.key: e.value >= 1 ? _main : _helper,
        };
    final map = {for (final e in colors.entries) e.key.name: _factor(e.value)};
    _web?.runJavaScript('plumbTint(${jsonEncode(map)})');
  }

  @override
  Widget build(BuildContext context) {
    return ModelViewer(
      src: 'assets/models/muscles.glb',
      alt: 'Anatomy model with muscles coloured',
      backgroundColor: Colors.transparent,
      cameraControls: true,
      disableZoom: true,
      disablePan: true,
      interactionPrompt: InteractionPrompt.none,
      cameraOrbit: '${widget.back ? 180 : 0}deg 82deg 100%',
      minCameraOrbit: 'auto 60deg auto',
      maxCameraOrbit: 'auto 100deg auto',
      fieldOfView: '28deg',
      shadowIntensity: 0.8,
      exposure: 1.05,
      loading: Loading.eager,
      relatedJs: _js,
      onWebViewCreated: (controller) => _web = controller,
      // The page reports when the model has loaded; colours sent before then
      // would be lost, so send them (and the facing side) at that moment.
      javascriptChannels: {
        JavascriptChannel(
          'PlumbReady',
          onMessageReceived: (_) {
            _tint();
            if (widget.back) _web?.runJavaScript('plumbFace(true)');
          },
        ),
        JavascriptChannel(
          'PlumbTap',
          onMessageReceived: (message) {
            final group = MuscleGroup.values.where((m) => m.name == message.message).firstOrNull;
            if (group != null) widget.onMuscleTap?.call(group);
          },
        ),
      },
    );
  }
}
