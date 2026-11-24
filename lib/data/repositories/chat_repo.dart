import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:randomchat/core/providers.dart';
import 'package:randomchat/core/services/word_filter_service.dart';

class ChatRepo {
  final FirebaseFirestore db;

  ChatRepo({required this.db});

  /// Creates a new chat or returns the existing active random chat between two users.
  /// ID chats always start a new independent conversation.
  /// Random chats are unique per active pair.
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
    // Only search for existing chat if it's a random chat
    if (source == 'random') {
      final QuerySnapshot<Map<String, dynamic>> existing = await db
          .collection('chats')
          .where('participants', arrayContains: uidA)
          .get();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in existing.docs) {
        final data = doc.data();
        final List<dynamic>? participants =
            data['participants'] as List<dynamic>?;
        final String chatSource = (data['source'] as String?) ?? 'random';
        final List<dynamic> deletedBy = data['deletedBy'] ?? [];

        // If it's a random chat between these two users and NOT deleted by uidA
        if (chatSource == 'random' &&
            participants != null &&
            participants.contains(uidB) &&
            !deletedBy.contains(uidA)) {
          return doc.reference;
        }
      }
    }

    // Create a new independent chat (always for 'id', or when no active 'random' chat exists)
    final DocumentReference<Map<String, dynamic>> ref = await db
        .collection('chats')
        .add(<String, dynamic>{
          'participants': <String>[uidA, uidB],
          'participantNames': <String, String>{uidA: nameA, uidB: nameB},
          'participantPhotos': <String, String?>{uidA: photoA, uidB: photoB},
          'creatorId': creatorId ?? uidA,
          'source': source,
          'lastMessage': null,
          'lastTimestamp': FieldValue.serverTimestamp(),
          'unreadBy': <String>[uidB],
          'unreadCount_$uidA': 0,
          'unreadCount_$uidB': 0,
          'deletedBy': <String>[],
          'blockedBy': <String>[],
        });
    return ref;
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

    final DocumentReference<Map<String, dynamic>> chatRef = db
        .collection('chats')
        .doc(chatId);
    final DocumentReference<Map<String, dynamic>> msgRef = chatRef
        .collection('messages')
        .doc(messageId);

    // Mark other participants as having unread messages
    final List<String> unreadBy = participants
        .where((uid) => uid != senderId)
        .toList();

    final String displayMessage = sanitizedText.trim().isNotEmpty
        ? sanitizedText.trim()
        : (audioUrl != null
              ? '🎵 Voice note'
              : (mediaUrl != null ? '📷 Photo' : ''));

    final Map<String, dynamic> chatUpdates = <String, dynamic>{
      'lastMessage': displayMessage,
      'lastTimestamp': FieldValue.serverTimestamp(),
      'unreadBy': unreadBy,
      'deletedBy': <String>[], // Un-hide for participants on new message
      'isTyping_$senderId': false, // Reset typing status on send
    };

    for (final p in participants) {
      if (p != senderId) {
        chatUpdates['unreadCount_$p'] = FieldValue.increment(1);
      }
    }

    final Map<String, dynamic> messageData = <String, dynamic>{
        'senderId': senderId,
        'text': sanitizedText,
        'mediaUrl': mediaUrl,
        'audioUrl': audioUrl,
        'audioDuration': audioDuration,
        'seen': false,
        'createdAt': FieldValue.serverTimestamp(),
        'reactions': <String, String>{},
        'replyTo': replyTo,
      };

    if (messageId == null) {
      final WriteBatch batch = db.batch()
        ..set(msgRef, messageData)
        ..update(chatRef, chatUpdates);
      await batch.commit();
      return;
    }

    await db.runTransaction<void>((transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> existingMessage =
          await transaction.get(msgRef);
      if (existingMessage.exists) return;

      transaction
        ..set(msgRef, messageData)
        ..update(chatRef, chatUpdates);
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
  /// Server rules strictly enforce the 1-hour window from createdAt using request.time.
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

    final DocumentReference<Map<String, dynamic>> chatRef =
        db.collection('chats').doc(chatId);
    final DocumentReference<Map<String, dynamic>> msgRef =
        chatRef.collection('messages').doc(messageId);

    // Update message text, server timestamp for editedAt, and isEdited flag
    await msgRef.update(<String, dynamic>{
      'text': sanitized,
      'editedAt': FieldValue.serverTimestamp(),
      'isEdited': true,
    });

    // Keep chat lastMessage preview consistent if this was the latest message,
    // without altering ordering timestamps or unread counts.
    try {
      final latestMsgs = await chatRef
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();

      if (latestMsgs.docs.isNotEmpty && latestMsgs.docs.first.id == messageId) {
        await chatRef.update(<String, dynamic>{
          'lastMessage': sanitized,
        });
      }
    } catch (e) {
      debugPrint('Could not update lastMessage preview on edit: $e');
    }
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

  /// Deletes a specific message (e.g. photo) for both sides in the chat.
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    final DocumentReference<Map<String, dynamic>> chatRef = db
        .collection('chats')
        .doc(chatId);
    final DocumentReference<Map<String, dynamic>> msgRef = chatRef
        .collection('messages')
        .doc(messageId);

    await msgRef.delete();

    // Check and update lastMessage if needed
    try {
      final latestMsgs = await chatRef
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();

      if (latestMsgs.docs.isNotEmpty) {
        final latestData = latestMsgs.docs.first.data();
        final String text = (latestData['text'] as String?) ?? '';
        final String? mediaUrl = latestData['mediaUrl'] as String?;
        final String displayMessage = text.trim().isNotEmpty
            ? text.trim()
            : (mediaUrl != null ? '📷 Photo' : '');
        await chatRef.update({
          'lastMessage': displayMessage,
          'lastTimestamp':
              latestData['createdAt'] ?? FieldValue.serverTimestamp(),
        });
      } else {
        await chatRef.update({'lastMessage': null});
      }
    } catch (_) {}
  }

  /// Marks the chat as deleted for a user. If all participants have deleted it,
  /// completely removes the chat document and all its messages subcollection docs.
  Future<void> deleteChat({required String chatId, required String uid}) async {
    final DocumentReference<Map<String, dynamic>> chatRef = db
        .collection('chats')
        .doc(chatId);

    try {
      final doc = await chatRef.get();
      if (!doc.exists) return;

      final data = doc.data() ?? {};
      final List<dynamic> participants = List.from(data['participants'] ?? []);
      final List<dynamic> deletedBy = List.from(data['deletedBy'] ?? []);

      if (!deletedBy.contains(uid)) {
        deletedBy.add(uid);
      }

      // If every participant has deleted the chat, delete it completely
      final bool allDeleted =
          participants.isNotEmpty &&
          participants.every((p) => deletedBy.contains(p));

      if (allDeleted) {
        // Delete all messages subcollection
        final messages = await chatRef.collection('messages').get();
        final WriteBatch batch = db.batch();
        for (final m in messages.docs) {
          batch.delete(m.reference);
        }
        batch.delete(chatRef);
        await batch.commit();
      } else {
        await chatRef.update({
          'deletedBy': FieldValue.arrayUnion([uid]),
        });
      }
    } catch (_) {
      await chatRef.update({
        'deletedBy': FieldValue.arrayUnion([uid]),
      });
    }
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
  return ChatRepo(db: db);
});
