/// Muscle groups shown on the body model and used to name training days.
enum MuscleGroup {
  chest('Chest', BodyRegion.chest),
  shoulders('Shoulders', BodyRegion.shoulders),
  traps('Traps', BodyRegion.back),
  lats('Lats and upper back', BodyRegion.back),
  lowerBack('Lower back', BodyRegion.back),
  biceps('Biceps', BodyRegion.biceps),
  triceps('Triceps', BodyRegion.triceps),
  forearms('Forearms', BodyRegion.forearms),
  abs('Abs', BodyRegion.core),
  obliques('Obliques', BodyRegion.core),
  glutes('Glutes', BodyRegion.legs),
  quads('Quads', BodyRegion.legs),
  hamstrings('Hamstrings', BodyRegion.legs),
  calves('Calves', BodyRegion.legs);

  const MuscleGroup(this.label, this.region);
  final String label;
  final BodyRegion region;
}

/// The coarser parts a training day is named after ("Chest and triceps day").
enum BodyRegion {
  chest('chest'),
  back('back'),
  shoulders('shoulders'),
  biceps('biceps'),
  triceps('triceps'),
  forearms('forearms'),
  core('core'),
  legs('legs');

  const BodyRegion(this.word);
  final String word;
}
