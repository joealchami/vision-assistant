import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';

/// One object detected by the AI server.
/// [box] uses normalized coordinates (0.0 to 1.0) of the image,
/// so it fits any screen size.
class DetectedObject {
  const DetectedObject({
    required this.name,
    required this.position,
    required this.distanceM,
    required this.box,
    this.hazard = false,
  });

  final String name; // "Chair"
  final String position; // "left", "center", "right", "ahead"
  final double distanceM; // approximate distance in meters
  final Rect box; // normalized bounding box
  final bool hazard; // stairs, drops: red tag

  String get label {
    final d = distanceM == distanceM.roundToDouble()
        ? distanceM.toStringAsFixed(0)
        : distanceM.toStringAsFixed(1);
    return '$name · $position · $d m';
  }

  /// Builds an object from the server's /describe JSON.
  /// Expects: {"name","position","distance_m","box":[left,top,right,bottom],"hazard"}
  factory DetectedObject.fromJson(Map<String, dynamic> json) {
    final b = (json['box'] as List).map((v) => (v as num).toDouble()).toList();
    return DetectedObject(
      name: json['name'] as String,
      position: json['position'] as String,
      distanceM: (json['distance_m'] as num).toDouble(),
      box: Rect.fromLTRB(b[0], b[1], b[2], b[3]),
      hazard: json['hazard'] as bool? ?? false,
    );
  }
}

/// Draws a white outline and a tag around each detected object.
/// Put it on top of the camera preview in a Stack.
/// Shows at most the 3 closest objects, so the image stays readable.
class ObjectOverlay extends StatelessWidget {
  const ObjectOverlay({super.key, required this.objects, this.maxObjects = 3});

  final List<DetectedObject> objects;
  final int maxObjects;

  @override
  Widget build(BuildContext context) {
    final shown = [...objects]..sort((a, b) => a.distanceM.compareTo(b.distanceM));
    final visible = shown.take(maxObjects).toList();

    // The spoken text already describes these objects,
    // so the screen reader skips the overlay.
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, size) {
          final w = size.maxWidth;
          final h = size.maxHeight;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final o in visible)
                Positioned(
                  left: o.box.left * w,
                  top: o.box.top * h,
                  width: o.box.width * w,
                  height: o.box.height * h,
                  child: _ObjectBox(object: o),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ObjectBox extends StatelessWidget {
  const _ObjectBox({required this.object});

  final DetectedObject object;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.white, width: 2),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
          ),
        ),
        Positioned(
          left: -2,
          top: -30,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: object.hazard ? AppColors.red : AppColors.teal,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              object.label,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
