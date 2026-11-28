import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Step 6.15 (privacy): faces are blurred on the phone BEFORE any picture is
/// saved in Firebase (live watching, replay pictures, session video).
///
/// The AI server finds the faces in every photo (OpenCV, front and side) and
/// sends them with its answer ("faces"). The phone pixelates them, and as a
/// backup also the head of every "person" the server found (top of the box).
/// Each area is made a bit bigger, pixelated, then the picture is shrunk to 480 px.
///
/// If the server did not check the faces (no "faces" in its answer), the
/// picture is NOT saved at all. Always on: it is not a setting.
/// (Plain Dart, no extra Android package: version 6.15 used ML Kit, which
/// crashed the release app on start.)
class PrivacyBlur {
  PrivacyBlur._();

  /// The ONLY way a camera picture is prepared for Firebase.
  /// [faces]: from the server, [left, top, right, bottom] as fractions (null = not checked).
  /// [objects]: what the server found (name, box), for the heads of people.
  /// Returns (jpeg, width, height), or null when the picture must not be saved.
  static Future<(Uint8List, int, int)?> thumbnail(
    Uint8List jpeg, {
    required List<List<double>>? faces,
    List<Map<String, dynamic>> objects = const [],
  }) async {
    if (faces == null) {
      debugPrint('Vision Assistant: faces not checked by the server, picture not saved');
      return null;
    }
    final areas = <List<double>>[
      ...faces,
      for (final o in objects)
        if (o['name'] == 'person' && o['box'] is List && (o['box'] as List).length == 4) _headOf(o['box'] as List),
    ];
    final result = await compute(_blurAndShrink, (jpeg, areas));
    if (result.$2 == 0) return null;
    return result;
  }

  /// The head of a person = the top 30% of the person's box (fractions).
  static List<double> _headOf(List box) {
    final l = (box[0] as num).toDouble(), t = (box[1] as num).toDouble();
    final r = (box[2] as num).toDouble(), b = (box[3] as num).toDouble();
    return [l, t, r, t + (b - t) * 0.30];
  }

  /// Runs off the main thread: pixelate every area (fractions), then shrink to 480 px.
  static (Uint8List, int, int) _blurAndShrink((Uint8List, List<List<double>>) job) {
    final (jpeg, areas) = job;
    final image = img.decodeJpg(jpeg);
    if (image == null) return (Uint8List(0), 0, 0);
    final w = image.width.toDouble(), h = image.height.toDouble();

    for (final f in areas) {
      final a = [f[0] * w, f[1] * h, f[2] * w, f[3] * h];
      // 25% bigger on each side: hair, chin and ears too.
      final padX = (a[2] - a[0]) * 0.25, padY = (a[3] - a[1]) * 0.25;
      final x = (a[0] - padX).clamp(0, w - 1).toInt();
      final y = (a[1] - padY).clamp(0, h - 1).toInt();
      final right = (a[2] + padX).clamp(0, w).toInt();
      final bottom = (a[3] + padY).clamp(0, h).toInt();
      final width = right - x, height = bottom - y;
      if (width < 2 || height < 2) continue;
      final area = img.copyCrop(image, x: x, y: y, width: width, height: height);
      img.pixelate(area, size: (width / 6).ceil().clamp(4, 64)); // big blocks: not recognisable
      img.compositeImage(image, area, dstX: x, dstY: y);
    }

    final landscape = image.width >= image.height;
    final small = img.copyResize(image, width: landscape ? 480 : null, height: landscape ? null : 480);
    return (Uint8List.fromList(img.encodeJpg(small, quality: 65)), small.width, small.height);
  }
}
