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
  const AnatomyModel({super.key, required this.intensity, required this.back});

  /// 0..1 per muscle group: 1 for main muscles, 0.5 for muscles that helped.
  final Map<MuscleGroup, double> intensity;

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
    const v = plumb.pending[m.name.substring(6)] || 0;
    const c = v >= 1 ? [1.0, 0.14, 0.09, 1] : v > 0 ? [1.0, 0.62, 0.52, 1] : [1, 1, 1, 1];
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
})();
''';

  @override
  void didUpdateWidget(AnatomyModel old) {
    super.didUpdateWidget(old);
    if (!_sameIntensity(old.intensity, widget.intensity)) _tint();
    if (old.back != widget.back) {
      _web?.runJavaScript('plumbFace(${widget.back})');
    }
  }

  static bool _sameIntensity(Map<MuscleGroup, double> a, Map<MuscleGroup, double> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  void _tint() {
    final map = {for (final e in widget.intensity.entries) e.key.name: e.value};
    _web?.runJavaScript('plumbTint(${jsonEncode(map)})');
  }

  @override
  Widget build(BuildContext context) {
    return ModelViewer(
      src: 'assets/models/muscles.glb',
      alt: 'Anatomy model with the muscles you trained shown in red',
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
      },
    );
  }
}
