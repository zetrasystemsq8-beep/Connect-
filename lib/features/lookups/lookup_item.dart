class LookupItem {
  const LookupItem({
    required this.id,
    required this.name,
    this.isCurrent = false,
  });

  final String id;
  final String name;
  final bool isCurrent;
}

class AcademicLevels {
  /// Level numbers are structural (100 to 600), not institutional data.
  static const items = [
    LookupItem(id: '100', name: '100 Level'),
    LookupItem(id: '200', name: '200 Level'),
    LookupItem(id: '300', name: '300 Level'),
    LookupItem(id: '400', name: '400 Level'),
    LookupItem(id: '500', name: '500 Level'),
    LookupItem(id: '600', name: '600 Level'),
  ];
}
