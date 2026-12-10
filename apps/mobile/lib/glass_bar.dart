import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'home_button_visibility.dart';

/// iPhone (iOS 26): the bottom bar over the YouTube pages is the system's own
/// glass, drawn natively above the page (SceneDelegate.swift, channel
/// `transpono/glass_bar`). Nothing happens on other platforms or systems.
abstract final class GlassBar {
  static const MethodChannel _channel = MethodChannel('transpono/glass_bar');
  static void Function(String name)? _onTap;
  static String? _sent;
  static bool _asked = false;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Asks once whether the system has the glass; sets [nativeGlassBar].
  static Future<void> checkAvailable() async {
    if (!_supported || _asked) return;
    _asked = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tap' && call.arguments is String) {
        _onTap?.call(call.arguments as String);
      }
      return null;
    });
    // The iPhone side may set up its channel a moment after the app
    // starts: a few tries before giving up on the glass.
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        nativeGlassBar.value =
            await _channel.invokeMethod<bool>('available') ?? false;
        return;
      } on MissingPluginException {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      } on Object {
        break;
      }
    }
    nativeGlassBar.value = false;
  }

  /// The pages that drive the bar, the last one on top (the player page
  /// over the browse page). Only the top one updates the bar; when it
  /// leaves, the one under it takes the bar back ([onResume]), so the bar
  /// is never left hidden by a page that is gone, and two pages never
  /// update it in turn.
  static final List<(void Function(String), VoidCallback?)> _hosts = [];

  static void attach(
    void Function(String name) onTap, {
    VoidCallback? onResume,
  }) {
    _hosts.removeWhere((host) => host.$1 == onTap);
    _hosts.add((onTap, onResume));
    _onTap = onTap;
  }

  /// Whether [onTap] is the one the bar talks to now (a page that is leaving
  /// must not hide a bar the next page already took over).
  static bool isAttached(void Function(String name) onTap) => _onTap == onTap;

  /// Whether some page still drives the bar.
  static bool get hasHost => _onTap != null;

  static void detach(void Function(String name) onTap) {
    final bool top = _onTap == onTap;
    _hosts.removeWhere((host) => host.$1 == onTap);
    if (!top) return;
    if (_hosts.isEmpty) {
      _onTap = null;
      return;
    }
    _onTap = _hosts.last.$1;
    _hosts.last.$2?.call();
  }

  /// The icons the system has no symbol for (PNG, 3x): name → bytes.
  static Future<void> setIcons(Map<String, Uint8List> icons) async {
    if (!nativeGlassBar.value) return;
    try {
      await _channel.invokeMethod<void>('icons', icons);
    } on Object {
      // The bar keeps the system's stand-in symbol.
    }
  }

  /// Shakes one of the bar's buttons: "not now".
  static void shake(String name) {
    if (!nativeGlassBar.value) return;
    unawaited(
      _channel.invokeMethod<void>('shake', name).catchError((Object _) {}),
    );
  }

  static void update({
    required bool visible,
    String selected = '',
    String avatar = '',
    bool dark = true,
    bool music = false,
  }) {
    if (!nativeGlassBar.value) return;
    final String state = '$visible|$selected|$avatar|$dark|$music';
    if (state == _sent) return;
    _sent = state;
    unawaited(
      _channel
          .invokeMethod<void>('update', <String, Object>{
            'visible': visible,
            'selected': selected,
            'avatar': avatar,
            'dark': dark,
            // YouTube Music: the second and fourth buttons are "explore"
            // and the library (still named "shorts" and "you" on the wire).
            'music': music,
          })
          .catchError((Object _) {}),
    );
  }
}
