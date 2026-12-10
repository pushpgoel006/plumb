import 'package:flutter/material.dart';

import '../../gym/gym_catalog.dart';

/// The icon for a muscle group, used in the Workout list and Progress.
IconData categoryIcon(GymCategory c) => switch (c) {
  GymCategory.chest => Icons.fitness_center_rounded,
  GymCategory.back => Icons.rowing_rounded,
  GymCategory.shoulders => Icons.accessibility_new_rounded,
  GymCategory.arms => Icons.sports_gymnastics_rounded,
  GymCategory.legs => Icons.directions_walk_rounded,
  GymCategory.core => Icons.self_improvement_rounded,
  GymCategory.cardio => Icons.directions_run_rounded,
  GymCategory.fullBody => Icons.sports_martial_arts_rounded,
};
