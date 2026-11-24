import 'package:cloud_firestore/cloud_firestore.dart';

const Duration onlineWindow = Duration(minutes: 2);
const Duration typingWindow = Duration(seconds: 8);
const Duration presenceClockSkewTolerance = Duration(seconds: 30);

bool isUserOnline(Timestamp? lastActiveAt, {DateTime? now}) {
  if (lastActiveAt == null) return false;
  final Duration age = (now ?? DateTime.now()).difference(
    lastActiveAt.toDate(),
  );
  return age >= -presenceClockSkewTolerance && age < onlineWindow;
}

bool isUserTyping({
  required bool isTyping,
  required Timestamp? typingAt,
  DateTime? now,
}) {
  if (!isTyping || typingAt == null) return false;
  final Duration age = (now ?? DateTime.now()).difference(typingAt.toDate());
  return age >= -presenceClockSkewTolerance && age < typingWindow;
}
