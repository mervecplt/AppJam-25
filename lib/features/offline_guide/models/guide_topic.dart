/// Guide step data model for offline guide screens
class GuideStep {
  final String stepNumber;
  final String title;
  final String description;
  final String? imagePath;

  const GuideStep({
    required this.stepNumber,
    required this.title,
    required this.description,
    this.imagePath,
  });
}

/// Guide topic data model for offline guide screens
class GuideTopic {
  final String id;
  final String title;
  final String description;
  final String? imagePath;
  final List<GuideStep> steps;

  const GuideTopic({
    required this.id,
    required this.title,
    required this.description,
    this.imagePath,
    this.steps = const [],
  });
}
