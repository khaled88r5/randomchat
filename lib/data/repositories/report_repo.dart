import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/providers.dart';

class ReportRepo {
  final FirebaseFirestore db;

  ReportRepo({required this.db});

  /// Submits a report against another user.
  /// Creates a report document and increments the reported user's reportCount.
  Future<void> submitReport({
    required String reporterUid,
    required String reportedUid,
    required String reason,
    String? details,
  }) async {
    final WriteBatch batch = db.batch();

    // Create report document
    final DocumentReference<Map<String, dynamic>> reportRef =
        db.collection('reports').doc();
    batch.set(reportRef, <String, dynamic>{
      'reporterUid': reporterUid,
      'reportedUid': reportedUid,
      'reason': reason,
      'details': details,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Increment report count on the reported user
    final DocumentReference<Map<String, dynamic>> userRef =
        db.collection('users').doc(reportedUid);
    batch.update(userRef, {
      'reportCount': FieldValue.increment(1),
    });

    await batch.commit();

    // Check if user should be auto-flagged (3+ reports)
    final DocumentSnapshot<Map<String, dynamic>> userDoc =
        await userRef.get();
    final int count = (userDoc.data()?['reportCount'] as int?) ?? 0;
    if (count >= 3) {
      await userRef.update({'isReported': true});
    }
  }
}

final Provider<ReportRepo> reportRepoProvider = Provider<ReportRepo>((ref) {
  final FirebaseFirestore db = ref.read(firestoreProvider);
  return ReportRepo(db: db);
});
