/// One server of an [OutboundGroup].
class OutboundGroupItem {
  /// Creates an item.
  const OutboundGroupItem({
    required this.tag,
    required this.name,
    required this.type,
    this.delay = -1,
  });

  /// Tag to pass to `V2rayBox.selectOutbound`.
  final String tag;

  /// Profile name, or the tag when the profile has none.
  final String name;

  /// Protocol as the core names it.
  final String type;

  /// Last measured delay in milliseconds, or -1.
  final int delay;
}

/// A group of servers inside the running core.
class OutboundGroup {
  /// Creates a group.
  const OutboundGroup({
    required this.tag,
    required this.type,
    required this.selected,
    required this.items,
  });

  /// Tag of the group.
  final String tag;

  /// `Selector` or `URLTest`.
  final String type;

  /// Tag of the member in use.
  final String selected;

  /// The members.
  final List<OutboundGroupItem> items;

  /// Whether `V2rayBox.selectOutbound` works on it.
  bool get isSelectable => type == 'Selector';
}
