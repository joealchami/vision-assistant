import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config.dart';

/// Prepares a camera photo for the server, as the API contract asks:
/// upright, JPEG, longest side 640 px.
/// Runs in a background isolate (compute), so the camera never freezes.
Future<Uint8List> preparePhoto(Uint8List cameraJpeg) =>
    compute(_shrink, cameraJpeg);

Uint8List _shrink(Uint8List jpeg) {
  final decoded = img.decodeJpg(jpeg);
  if (decoded == null) return jpeg; // cannot read it: send it as it is

  // Phones store photos sideways plus a "rotate me" note (EXIF).
  // bakeOrientation really turns the pixels, so the server sees it upright
  // and "left" / "right" in the description are correct.
  final upright = img.bakeOrientation(decoded);

  const maxSide = AppConfig.photoMaxSide;
  final longest = max(upright.width, upright.height);
  final small = longest <= maxSide
      ? upright
      : (upright.width >= upright.height
            ? img.copyResize(
                upright,
                width: maxSide,
              ) // height follows, no stretching
            : img.copyResize(upright, height: maxSide));

  return img.encodeJpg(small, quality: 80);
}
