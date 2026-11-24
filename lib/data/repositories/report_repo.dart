import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/providers.dart';

class ReportRepo {
  final FirebaseFirestore db;

  ReportRepo({required this.db});

  /// Submits a report against another user.
  /// Creates a report document with server timestamp.
  /// Moderation counters and auto-flagging are server-managed.
  Future<void> submitReport({
    required String reporterUid,
    required String reportedUid,
    required String reason,
    String? details,
  }) async {
    // Unique deterministic document ID prevents duplicate reports from inflating counts
    final DocumentReference<Map<String, dynamic>> reportRef =
        db.collection('reports').doc('${reporterUid}_$reportedUid');

    await reportRef.set(<String, dynamic>{
      'reporterUid': reporterUid,
      'reportedUid': reportedUid,
      'reason': reason,
      'details': details,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

final Provider<ReportRepo> reportRepoProvider = Provider<ReportRepo>((ref) {
  final FirebaseFirestore db = ref.read(firestoreProvider);
  return ReportRepo(db: db);
});
