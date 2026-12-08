class InterestOption {
  const InterestOption(this.title, this.category);
  final String title;
  final String category;
}

Map<String, List<String>> groupInterests(List<InterestOption> options) {
  final groups = <String, List<String>>{};
  for (final option in options) {
    groups.putIfAbsent(option.category, () => []).add(option.title);
  }
  return groups;
}
