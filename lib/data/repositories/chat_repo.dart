import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/core/services/word_filter_service.dart';

class ChatRepo {
  final FirebaseFirestore db;
  final FirebaseFunctions functions;

  ChatRepo({
    required this.db,
    FirebaseFunctions? functions,
  }) : functions = functions ?? FirebaseFunctions.instance;

  /// Creates a new chat or returns an existing active random chat between two users.
  /// Calls the trusted createChat Cloud Function which validates quota, blocking,
  /// and deduplicates in one atomic transaction.
  Future<DocumentReference<Map<String, dynamic>>> createOrGetChat({
    required String uidA,
    required String uidB,
    required String nameA,
    required String nameB,
    String? photoA,
    String? photoB,
    String? creatorId,
    String source = 'random', // 'random' | 'id'
  }) async {
    final HttpsCallable callable = functions.httpsCallable('createChat');
    final HttpsCallableResult result = await callable.call<Map<String, dynamic>>({
      'targetUid': uidB,
      'customName': nameA,
      'source': source,
    });
    final Map<dynamic, dynamic> data =
        result.data is Map ? result.data as Map : {};
    final String chatId = (data['chatId'] as String?) ?? '';
    if (chatId.isEmpty) {
      throw StateError('Failed to create or retrieve chat');
    }
    return db.collection('chats').doc(chatId);
  }

  /// Streams all chats that the user is part of.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamChatsForUser({
    required String uid,
  }) {
    return db
        .collection('chats')
        .where('participants', arrayContains: uid)
        .snapshots();
  }

  /// Streams messages in a chat, ordered by creation time descending.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamMessages({
    required String chatId,
  }) {
    return db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots();
  }

  /// Sets whether targetUid is allowed to send voice notes in this chat.
  Future<void> setVoicePermission({
    required String chatId,
    required String targetUid,
    required bool allowed,
  }) {
    return db.collection('chats').doc(chatId).update({
      'allowVoice_$targetUid': allowed,
    });
  }

  /// Sends a message and updates chat metadata atomically.
  /// Sends a message and updates chat metadata atomically via the trusted sendMessage Cloud Function.
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    required List<String> participants,
    String? messageId,
    String? mediaUrl,
    String? audioUrl,
    int? audioDuration,
    Map<String, dynamic>? replyTo,
  }) async {
    final String sanitizedText = WordFilterService.sanitize(text);
    final String finalMessageId = messageId ??
        db.collection('chats').doc(chatId).collection('messages').doc().id;

    final HttpsCallable callable = functions.httpsCallable('sendMessage');
    await callable.call<Map<String, dynamic>>({
      'chatId': chatId,
      'messageId': finalMessageId,
      'text': sanitizedText,
      'mediaUrl': mediaUrl,
      'audioUrl': audioUrl,
      'audioDuration': audioDuration,
      'replyTo': replyTo,
    });
  }

  /// Sets live typing status for a participant in a chat.
  Future<void> setTypingStatus({
    required String chatId,
    required String uid,
    required bool isTyping,
  }) {
    return db.collection('chats').doc(chatId).update({
      'isTyping_$uid': isTyping,
      'typingAt_$uid': isTyping
          ? FieldValue.serverTimestamp()
          : FieldValue.delete(),
    });
  }

  /// Attaches or toggles an emoji reaction on a message doc.
  Future<void> toggleReaction({
    required String chatId,
    required String messageId,
    required String uid,
    required String emoji,
  }) async {
    final DocumentReference<Map<String, dynamic>> msgRef = db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(messageId);

    final doc = await msgRef.get();
    if (!doc.exists) return;

    final Map<String, dynamic> reactions = Map<String, dynamic>.from(
      doc.data()?['reactions'] ?? {},
    );

    if (reactions[uid] == emoji) {
      reactions.remove(uid); // Toggle off if already selected
    } else {
      reactions[uid] = emoji;
    }

    await msgRef.update({'reactions': reactions});
  }

  /// Edits the text of an existing outgoing text message within the 1-hour window.
  /// Calls the trusted editMessageText Cloud Function which enforces authorship,
  /// 1-hour boundary, and updates lastMessage preview atomically.
  Future<void> editMessageText({
    required String chatId,
    required String messageId,
    required String newText,
    required DateTime createdAt,
  }) async {
    final String sanitized = WordFilterService.sanitize(newText).trim();
    if (sanitized.isEmpty) {
      throw ArgumentError('Message text cannot be empty');
    }
    if (sanitized.length > 2000) {
      throw ArgumentError('Message text exceeds maximum length of 2000 characters');
    }

    // Client-side quick check before issuing network request
    final Duration age = DateTime.now().difference(createdAt);
    if (age >= const Duration(hours: 1) || age.isNegative) {
      throw StateError('Editing window has expired. Messages can only be edited within 1 hour.');
    }

    final HttpsCallable callable = functions.httpsCallable('editMessageText');
    await callable.call<Map<String, dynamic>>({
      'chatId': chatId,
      'messageId': messageId,
      'newText': sanitized,
    });
  }

  /// Sets whether targetUid is allowed to send media/photos in this chat.
  Future<void> setMediaPermission({
    required String chatId,
    required String targetUid,
    required bool allowed,
  }) {
    return db.collection('chats').doc(chatId).update({
      'allowMedia_$targetUid': allowed,
    });
  }

  /// Clears the unread status for a user in a chat and marks incoming messages as seen.
  Future<void> markAsRead({required String chatId, required String uid}) async {
    final DocumentReference<Map<String, dynamic>> chatRef = db
        .collection('chats')
        .doc(chatId);

    try {
      final unreadMsgs = await chatRef
          .collection('messages')
          .where('seen', isEqualTo: false)
          .limit(50)
          .get();

      final incomingDocs = unreadMsgs.docs
          .where((doc) => doc.data()['senderId'] != uid)
          .toList();

      final WriteBatch batch = db.batch();
      bool hasUpdates = false;

      if (incomingDocs.isNotEmpty) {
        for (final doc in incomingDocs) {
          batch.update(doc.reference, {'seen': true});
        }
        hasUpdates = true;
      }

      // Check if chat doc unread status needs updating
      final chatDoc = await chatRef.get();
      if (chatDoc.exists) {
        final List<dynamic> unreadBy = chatDoc.data()?['unreadBy'] ?? [];
        final int count =
            (chatDoc.data()?['unreadCount_$uid'] as num?)?.toInt() ?? 0;
        if (unreadBy.contains(uid) || count > 0) {
          batch.update(chatRef, {
            'unreadBy': FieldValue.arrayRemove([uid]),
            'unreadCount_$uid': 0,
          });
          hasUpdates = true;
        }
      }

      if (hasUpdates) {
        await batch.commit();
      }
    } catch (_) {}
  }

  /// Soft-deletes (tombstones) a specific message for both sides in the chat.
  /// Calls the trusted deleteMessage Cloud Function which enforces sender-only tombstoning,
  /// updates lastMessage preview atomically, and denies restore/hard-deletes.
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    final HttpsCallable callable = functions.httpsCallable('deleteMessage');
    await callable.call<Map<String, dynamic>>({
      'chatId': chatId,
      'messageId': messageId,
    });
  }

  /// Marks the chat as deleted for a user.
  /// Final cleanup of subcollections is delegated to server-side automation.
  Future<void> deleteChat({required String chatId, required String uid}) async {
    final DocumentReference<Map<String, dynamic>> chatRef = db
        .collection('chats')
        .doc(chatId);

    await chatRef.update({
      'deletedBy': FieldValue.arrayUnion([uid]),
    });
  }

  /// Blocks a user: updates blocker's blockedUids array and updates chat's blockedBy array.
  Future<void> blockUser({
    required String chatId,
    required String myUid,
    required String otherUid,
  }) async {
    final WriteBatch batch = db.batch();
    batch.update(db.collection('users').doc(myUid), {
      'blockedUids': FieldValue.arrayUnion([otherUid]),
    });
    batch.update(db.collection('chats').doc(chatId), {
      'blockedBy': FieldValue.arrayUnion([myUid]),
    });
    await batch.commit();
  }

  /// Unblocks a user: removes from blocker's blockedUids array and updates chat's blockedBy array.
  Future<void> unblockUser({
    required String chatId,
    required String myUid,
    required String otherUid,
  }) async {
    final WriteBatch batch = db.batch();
    batch.update(db.collection('users').doc(myUid), {
      'blockedUids': FieldValue.arrayRemove([otherUid]),
    });
    batch.update(db.collection('chats').doc(chatId), {
      'blockedBy': FieldValue.arrayRemove([myUid]),
    });
    await batch.commit();
  }
}

final Provider<ChatRepo> chatRepoProvider = Provider<ChatRepo>((ref) {
  final FirebaseFirestore db = ref.read(firestoreProvider);
  final FirebaseFunctions functions = ref.read(functionsProvider);
  return ChatRepo(db: db, functions: functions);
});
