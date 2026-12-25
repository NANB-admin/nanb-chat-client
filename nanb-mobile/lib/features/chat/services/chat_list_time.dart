/// The time shown on a chat-list row: "6:11 AM" today, "Yesterday", otherwise
/// "11/09/2026".
String formatChatListTime(DateTime timestamp, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final local = timestamp.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  if (day == DateTime(current.year, current.month, current.day)) {
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
  }
  if (day == DateTime(current.year, current.month, current.day - 1)) {
    return 'Yesterday';
  }
  final month = local.month.toString().padLeft(2, '0');
  final date = local.day.toString().padLeft(2, '0');
  return '$month/$date/${local.year}';
}
