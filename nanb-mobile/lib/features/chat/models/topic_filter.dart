/// Narrows a message query to General ([topicId] null) or to one topic. The All
/// view uses no filter at all.
class TopicFilter {
  const TopicFilter(this.topicId);

  static const general = TopicFilter(null);

  final String? topicId;
}
