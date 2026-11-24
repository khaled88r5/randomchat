import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart' as fa;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:randomchat/data/repositories/chat_repo.dart';
import 'package:randomchat/data/repositories/user_repo.dart';
import 'package:randomchat/data/repositories/matching_repo.dart';
import 'package:randomchat/data/repositories/auth_repo.dart';
import 'package:randomchat/core/presence.dart';

// ──────────────────────────────────────────────────────────
// Firebase instance providers
// ──────────────────────────────────────────────────────────
final Provider<fa.FirebaseAuth> firebaseAuthProvider =
    Provider<fa.FirebaseAuth>((ref) => fa.FirebaseAuth.instance);

final Provider<FirebaseFirestore> firestoreProvider =
    Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

final Provider<FirebaseStorage> storageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

final Provider<FirebaseFunctions> functionsProvider = Provider<FirebaseFunctions>(
  (ref) => FirebaseFunctions.instance,
);

// ──────────────────────────────────────────────────────────
// Current user Firestore document stream
// ──────────────────────────────────────────────────────────
final AutoDisposeStreamProvider<DocumentSnapshot<Map<String, dynamic>>>
currentUserDocProvider = StreamProvider.autoDispose((ref) {
  final fa.FirebaseAuth auth = ref.read(firebaseAuthProvider);
  final String? uid = auth.currentUser?.uid;
  if (uid == null) {
    return Stream<DocumentSnapshot<Map<String, dynamic>>>.empty();
  }
  return ref.read(userRepoProvider).getUserStream(uid);
});

// ──────────────────────────────────────────────────────────
// User chats stream
// ──────────────────────────────────────────────────────────
final AutoDisposeStreamProvider<QuerySnapshot<Map<String, dynamic>>>
userChatsProvider =
    StreamProvider.autoDispose<QuerySnapshot<Map<String, dynamic>>>((ref) {
      final fa.FirebaseAuth auth = ref.read(firebaseAuthProvider);
      final String? uid = auth.currentUser?.uid;
      if (uid == null) {
        return Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
      }
      return ref.read(chatRepoProvider).streamChatsForUser(uid: uid);
    });

// ──────────────────────────────────────────────────────────
// Chat messages stream (per chat)
// ──────────────────────────────────────────────────────────
final AutoDisposeStreamProviderFamily<
  QuerySnapshot<Map<String, dynamic>>,
  String
>
chatMessagesProvider = StreamProvider.autoDispose
    .family<QuerySnapshot<Map<String, dynamic>>, String>(
      (ref, String chatId) =>
          ref.read(chatRepoProvider).streamMessages(chatId: chatId),
    );

// ──────────────────────────────────────────────────────────
// Online users stream
// ──────────────────────────────────────────────────────────
final AutoDisposeStreamProvider<QuerySnapshot<Map<String, dynamic>>>
onlineUsersProvider =
    StreamProvider.autoDispose<QuerySnapshot<Map<String, dynamic>>>((ref) {
      final fa.FirebaseAuth auth = ref.read(firebaseAuthProvider);
      final String? uid = auth.currentUser?.uid;
      if (uid == null) {
        return Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
      }
      return ref.read(userRepoProvider).streamOnlineUsers(excludeUid: uid);
    });

// ──────────────────────────────────────────────────────────
// Other user document stream provider family
// ──────────────────────────────────────────────────────────
final AutoDisposeStreamProviderFamily<
  DocumentSnapshot<Map<String, dynamic>>,
  String
>
otherUserDocProvider = StreamProvider.autoDispose
    .family<DocumentSnapshot<Map<String, dynamic>>, String>((ref, String uid) {
      return ref.read(userRepoProvider).getUserStream(uid);
    });

final AutoDisposeStreamProvider<DateTime> presenceClockProvider =
    StreamProvider.autoDispose<DateTime>((ref) async* {
      while (true) {
        yield DateTime.now();
        await Future<void>.delayed(const Duration(seconds: 15));
      }
    });

// ──────────────────────────────────────────────────────────
// Preload matching candidate notifier (Smart candidate queue)
// ──────────────────────────────────────────────────────────
class PreloadNotifier
    extends StateNotifier<QueryDocumentSnapshot<Map<String, dynamic>>?> {
  final Ref ref;
  Timer? _checkTimer;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _candidateQueue = [];

  PreloadNotifier(this.ref) : super(null) {
    _checkTimer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _checkOnlineStatus(),
    );
  }

  Future<void> preloadNext(Set<String> excludeUids, [String? tagFilter]) async {
    final uid = ref.read(authRepoProvider).currentUser?.uid;
    if (uid == null) return;

    if (_candidateQueue.isNotEmpty && tagFilter == null) {
      state = _candidateQueue.removeAt(0);
    } else {
      final candidate = await ref
          .read(matchingRepoProvider)
          .getRandomCandidate(
            currentUid: uid,
            excludeUids: excludeUids,
            tagFilter: tagFilter,
          );
      state = candidate;
    }

    // Continuously fill background buffer up to 3 candidates
    _fillBufferInBackground(uid, excludeUids, tagFilter);
  }

  Future<void> _fillBufferInBackground(
    String uid,
    Set<String> excludeUids,
    String? tagFilter,
  ) async {
    if (_candidateQueue.length >= 3) return;
    try {
      final Set<String> currentExcludes = Set.from(excludeUids);
      for (final doc in _candidateQueue) {
        currentExcludes.add(doc.id);
      }
      if (state != null) currentExcludes.add(state!.id);

      final next = await ref
          .read(matchingRepoProvider)
          .getRandomCandidate(
            currentUid: uid,
            excludeUids: currentExcludes,
            tagFilter: tagFilter,
          );
      if (next != null) {
        _candidateQueue.add(next);
      }
    } catch (_) {}
  }

  void consume() {
    state = null;
  }

  Future<void> _checkOnlineStatus() async {
    final candidate = state;
    if (candidate == null) return;

    try {
      final doc = await candidate.reference.get();
      if (doc.exists) {
        final data = doc.data();
        final Timestamp? lastActive = data?['lastActiveAt'] as Timestamp?;
        final bool isOnline = isUserOnline(lastActive);
        final bool show = data?['showInDiscover'] as bool? ?? true;

        if (!isOnline || !show) {
          state = null;
          await preloadNext({});
        }
      } else {
        state = null;
        await preloadNext({});
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    super.dispose();
  }
}

final StateNotifierProvider<
  PreloadNotifier,
  QueryDocumentSnapshot<Map<String, dynamic>>?
>
preloadProvider = StateNotifierProvider((ref) => PreloadNotifier(ref));
