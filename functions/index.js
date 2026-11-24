const functions = require('firebase-functions');
const admin = require('firebase-admin');

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

// ── Time & Clock Utilities ──
let defaultClock = () => Date.now();

function setClockForTesting(clockFn) {
  if (typeof clockFn === 'function') {
    defaultClock = clockFn;
  } else if (typeof clockFn === 'number') {
    defaultClock = () => clockFn;
  } else {
    defaultClock = () => Date.now();
  }
}

function getNow() {
  return defaultClock();
}

// Authoritative UTC Day Key
function getUtcTodayKey(timestampMs = getNow()) {
  const d = new Date(timestampMs);
  return d.toISOString().split('T')[0];
}

// Exact 1-Hour Time Policy Logic
const ONE_HOUR_MS = 60 * 60 * 1000;

function isEditWindowEligible(createdAtMs, currentMs = getNow()) {
  if (typeof createdAtMs !== 'number' || isNaN(createdAtMs)) return false;
  if (currentMs < createdAtMs) return false; // Clock tampering / future timestamp
  return (currentMs - createdAtMs) < ONE_HOUR_MS; // Allowed strictly BEFORE boundary, denied at or after
}

// ── Helper: Verify Block Status ──
function checkUserBlockState(callerUid, targetUid, callerBlockedUids, targetBlockedUids) {
  if (Array.isArray(callerBlockedUids) && callerBlockedUids.includes(targetUid)) {
    throw new functions.https.HttpsError(
      'failed-precondition',
      'You have blocked this user.'
    );
  }
  if (Array.isArray(targetBlockedUids) && targetBlockedUids.includes(callerUid)) {
    throw new functions.https.HttpsError(
      'failed-precondition',
      'This user has blocked you.'
    );
  }
}

// ── 1. Callable: createChat ──
const createChat = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated.');
  }

  const callerUid = context.auth.uid;
  const targetUid = data.targetUid;
  const customName = typeof data.customName === 'string' ? data.customName.trim() : null;
  const source = data.source === 'id' ? 'id' : 'random';

  if (!targetUid || typeof targetUid !== 'string' || targetUid.trim().length === 0) {
    throw new functions.https.HttpsError('invalid-argument', 'Valid targetUid is required.');
  }
  if (targetUid === callerUid) {
    throw new functions.https.HttpsError('invalid-argument', 'Cannot create a chat with yourself.');
  }

  const callerRef = db.collection('users').doc(callerUid);
  const targetRef = db.collection('users').doc(targetUid);

  return db.runTransaction(async (transaction) => {
    const [callerDoc, targetDoc] = await Promise.all([
      transaction.get(callerRef),
      transaction.get(targetRef),
    ]);

    if (!targetDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'Target user does not exist.');
    }
    if (!callerDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'Caller profile does not exist.');
    }

    const callerData = callerDoc.data() || {};
    const targetData = targetDoc.data() || {};

    // Validate profile-level blocking
    checkUserBlockState(
      callerUid,
      targetUid,
      callerData.blockedUids,
      targetData.blockedUids
    );

    // If source is 'random', check if an active (non-deleted) random chat already exists
    if (source === 'random') {
      const existingQuery = await db
        .collection('chats')
        .where('participants', 'array-contains', callerUid)
        .get();

      for (const doc of existingQuery.docs) {
        const cData = doc.data();
        if (
          cData.source === 'random' &&
          Array.isArray(cData.participants) &&
          cData.participants.includes(targetUid)
        ) {
          const deletedBy = Array.isArray(cData.deletedBy) ? cData.deletedBy : [];
          if (!deletedBy.includes(callerUid)) {
            // Found existing active conversation -> return without consuming quota!
            return { chatId: doc.id, isExisting: true };
          }
        }
      }
    }

    // ── Enforce Quota in the SAME Transaction ──
    const todayKey = getUtcTodayKey();
    const quotaDate = callerData.quotaDate || '';
    let quotaUsed = (quotaDate === todayKey) ? (callerData.quotaUsed || 0) : 0;
    const quotaBonus = callerData.quotaBonus || 0;
    const defaultDailyChats = 5;
    const remaining = (defaultDailyChats + quotaBonus) - quotaUsed;

    if (remaining <= 0) {
      throw new functions.https.HttpsError(
        'resource-exhausted',
        'Daily chat quota exceeded. Resets at UTC midnight.'
      );
    }

    // Deduct quota
    transaction.update(callerRef, {
      quotaDate: todayKey,
      quotaUsed: quotaUsed + 1,
    });

    // Create the chat document
    const chatRef = db.collection('chats').doc();
    transaction.set(chatRef, {
      participants: [callerUid, targetUid],
      participantNames: {
        [callerUid]: customName || callerData.displayName || 'Me',
        [targetUid]: targetData.displayName || 'User',
      },
      participantPhotos: {
        [callerUid]: callerData.photoUrl || null,
        [targetUid]: targetData.photoUrl || null,
      },
      creatorId: callerUid,
      source: source,
      lastMessage: null,
      lastMessageId: null,
      lastTimestamp: admin.firestore.FieldValue.serverTimestamp(),
      unreadBy: [],
      ['unreadCount_' + callerUid]: 0,
      ['unreadCount_' + targetUid]: 0,
      deletedBy: [],
      blockedBy: [],
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { chatId: chatRef.id, isExisting: false };
  });
});

// ── 2. Callable: sendMessage ──
const sendMessage = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated.');
  }

  const callerUid = context.auth.uid;
  const chatId = data.chatId;
  const messageId = data.messageId;
  const text = typeof data.text === 'string' ? data.text : '';
  const mediaUrl = typeof data.mediaUrl === 'string' ? data.mediaUrl : null;
  const audioUrl = typeof data.audioUrl === 'string' ? data.audioUrl : null;
  const audioDuration = typeof data.audioDuration === 'number' ? data.audioDuration : null;
  const replyTo = (data.replyTo && typeof data.replyTo === 'object') ? data.replyTo : null;

  if (!chatId || typeof chatId !== 'string') {
    throw new functions.https.HttpsError('invalid-argument', 'Valid chatId is required.');
  }
  if (!messageId || typeof messageId !== 'string' || messageId.trim().length === 0) {
    throw new functions.https.HttpsError('invalid-argument', 'Valid client messageId is required.');
  }

  const trimmedText = text.trim();
  if (trimmedText.length === 0 && !mediaUrl && !audioUrl) {
    throw new functions.https.HttpsError('invalid-argument', 'Message must contain text, photo, or audio.');
  }
  if (text.length > 2000) {
    throw new functions.https.HttpsError('invalid-argument', 'Message text exceeds 2000 characters.');
  }
  if (mediaUrl && mediaUrl.length > 1048576) {
    throw new functions.https.HttpsError('invalid-argument', 'Media photo exceeds 1 MB limit.');
  }
  if (audioUrl && audioUrl.length > 1048576) {
    throw new functions.https.HttpsError('invalid-argument', 'Audio voice note exceeds 1 MB limit.');
  }

  const chatRef = db.collection('chats').doc(chatId);
  const msgRef = chatRef.collection('messages').doc(messageId);

  return db.runTransaction(async (transaction) => {
    const chatDoc = await transaction.get(chatRef);
    if (!chatDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'Chat conversation does not exist.');
    }

    const chatData = chatDoc.data() || {};
    const participants = Array.isArray(chatData.participants) ? chatData.participants : [];
    if (!participants.includes(callerUid) || participants.length !== 2) {
      throw new functions.https.HttpsError('permission-denied', 'You are not a participant in this chat.');
    }

    const recipientUid = participants[0] === callerUid ? participants[1] : participants[0];

    // Check chat-level blocking
    const chatBlockedBy = Array.isArray(chatData.blockedBy) ? chatData.blockedBy : [];
    if (chatBlockedBy.includes(callerUid) || chatBlockedBy.includes(recipientUid)) {
      throw new functions.https.HttpsError('failed-precondition', 'Cannot send messages in a blocked chat.');
    }

    // Check profile-level blocking
    const [callerUserDoc, recipientUserDoc] = await Promise.all([
      transaction.get(db.collection('users').doc(callerUid)),
      transaction.get(db.collection('users').doc(recipientUid)),
    ]);
    checkUserBlockState(
      callerUid,
      recipientUid,
      callerUserDoc.data()?.blockedUids,
      recipientUserDoc.data()?.blockedUids
    );

    // Check recipient consent for media/voice
    if (mediaUrl && chatData['allowMedia_' + callerUid] !== true) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Recipient has not granted permission to send photos.'
      );
    }
    if (audioUrl && chatData['allowVoice_' + callerUid] !== true) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Recipient has not granted permission to send voice notes.'
      );
    }

    // ── Idempotency Check on messageId ──
    const existingMsgDoc = await transaction.get(msgRef);
    if (existingMsgDoc.exists) {
      const existingData = existingMsgDoc.data() || {};
      if (existingData.isDeleted) {
        throw new functions.https.HttpsError(
          'failed-precondition',
          'Cannot send or resurrect a deleted message ID.'
        );
      }
      // Check if this is an idempotent retry with identical payload and author
      const isIdentical =
        existingData.senderId === callerUid &&
        existingData.text === text &&
        (existingData.mediaUrl || null) === (mediaUrl || null) &&
        (existingData.audioUrl || null) === (audioUrl || null);

      if (isIdentical) {
        // Return success idempotently without duplicate unread count or writes
        return { success: true, messageId: messageId, isDuplicate: true };
      }

      // Reusing same messageId for different payload is rejected
      throw new functions.https.HttpsError(
        'already-exists',
        'Message ID already used for a different payload.'
      );
    }

    // Derive server-side preview text
    let derivedPreview = '';
    if (trimmedText.length > 0) {
      derivedPreview = trimmedText.length > 150 ? trimmedText.substring(0, 150) + '...' : trimmedText;
    } else if (mediaUrl) {
      derivedPreview = '📷 Photo';
    } else if (audioUrl) {
      derivedPreview = '🎵 Voice note';
    }

    // In the SAME transaction: create message and update chat metadata
    transaction.set(msgRef, {
      senderId: callerUid,
      text: text,
      mediaUrl: mediaUrl || null,
      audioUrl: audioUrl || null,
      audioDuration: audioDuration || null,
      seen: false,
      reactions: {},
      replyTo: replyTo || null,
      isDeleted: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    const chatUpdates = {
      lastMessage: derivedPreview,
      lastMessageId: messageId,
      lastTimestamp: admin.firestore.FieldValue.serverTimestamp(),
      unreadBy: admin.firestore.FieldValue.arrayUnion(recipientUid),
      ['unreadCount_' + recipientUid]: admin.firestore.FieldValue.increment(1),
      deletedBy: admin.firestore.FieldValue.arrayRemove(callerUid), // Unhide only for sender
      ['isTyping_' + callerUid]: false,
    };

    transaction.update(chatRef, chatUpdates);

    return { success: true, messageId: messageId, isDuplicate: false };
  });
});

// ── 3. Callable: editMessageText ──
const editMessageText = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated.');
  }

  const callerUid = context.auth.uid;
  const chatId = data.chatId;
  const messageId = data.messageId;
  const newText = typeof data.newText === 'string' ? data.newText.trim() : '';

  if (!chatId || !messageId) {
    throw new functions.https.HttpsError('invalid-argument', 'chatId and messageId are required.');
  }
  if (newText.length === 0) {
    throw new functions.https.HttpsError('invalid-argument', 'Message text cannot be empty.');
  }
  if (newText.length > 2000) {
    throw new functions.https.HttpsError('invalid-argument', 'Message text exceeds 2000 characters.');
  }

  const chatRef = db.collection('chats').doc(chatId);
  const msgRef = chatRef.collection('messages').doc(messageId);

  return db.runTransaction(async (transaction) => {
    const [chatDoc, msgDoc] = await Promise.all([
      transaction.get(chatRef),
      transaction.get(msgRef),
    ]);

    if (!chatDoc.exists || !msgDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'Chat or message not found.');
    }

    const chatData = chatDoc.data() || {};
    const msgData = msgDoc.data() || {};

    const participants = Array.isArray(chatData.participants) ? chatData.participants : [];
    if (!participants.includes(callerUid)) {
      throw new functions.https.HttpsError('permission-denied', 'You are not a member of this chat.');
    }

    if (msgData.senderId !== callerUid) {
      throw new functions.https.HttpsError('permission-denied', 'Only the original author can edit this message.');
    }

    if (msgData.isDeleted) {
      throw new functions.https.HttpsError('failed-precondition', 'Cannot edit a deleted message.');
    }

    if (msgData.mediaUrl != null || msgData.audioUrl != null) {
      throw new functions.https.HttpsError('failed-precondition', 'Only text messages can be edited.');
    }

    // 1-Hour Time Policy Evaluation
    const createdAt = msgData.createdAt;
    const createdAtMs = createdAt && typeof createdAt.toMillis === 'function' ? createdAt.toMillis() : null;
    if (!createdAtMs) {
      throw new functions.https.HttpsError('failed-precondition', 'Message has invalid server timestamp.');
    }

    const now = getNow();
    if (!isEditWindowEligible(createdAtMs, now)) {
      throw new functions.https.HttpsError(
        'deadline-exceeded',
        'Editing window expired. Messages can only be edited strictly within 1 hour of creation.'
      );
    }

    // Update message doc
    transaction.update(msgRef, {
      text: newText,
      editedAt: admin.firestore.FieldValue.serverTimestamp(),
      isEdited: true,
    });

    // In the SAME transaction: update lastMessage ONLY IF this message is the current lastMessageId
    if (chatData.lastMessageId === messageId) {
      transaction.update(chatRef, {
        lastMessage: newText,
      });
    }

    return { success: true, messageId: messageId };
  });
});

// ── 4. Callable: deleteMessage (Tombstone) ──
const deleteMessage = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'User must be authenticated.');
  }

  const callerUid = context.auth.uid;
  const chatId = data.chatId;
  const messageId = data.messageId;

  if (!chatId || !messageId) {
    throw new functions.https.HttpsError('invalid-argument', 'chatId and messageId are required.');
  }

  const chatRef = db.collection('chats').doc(chatId);
  const msgRef = chatRef.collection('messages').doc(messageId);

  return db.runTransaction(async (transaction) => {
    const [chatDoc, msgDoc] = await Promise.all([
      transaction.get(chatRef),
      transaction.get(msgRef),
    ]);

    if (!chatDoc.exists || !msgDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'Chat or message not found.');
    }

    const chatData = chatDoc.data() || {};
    const msgData = msgDoc.data() || {};

    const participants = Array.isArray(chatData.participants) ? chatData.participants : [];
    if (!participants.includes(callerUid)) {
      throw new functions.https.HttpsError('permission-denied', 'You are not a member of this chat.');
    }

    if (msgData.senderId !== callerUid) {
      throw new functions.https.HttpsError('permission-denied', 'Only the original sender can delete this message.');
    }

    if (msgData.isDeleted) {
      return { success: true, alreadyDeleted: true };
    }

    // Soft-delete / Tombstone message
    transaction.update(msgRef, {
      isDeleted: true,
      deletedAt: admin.firestore.FieldValue.serverTimestamp(),
      text: '',
      mediaUrl: null,
      audioUrl: null,
    });

    // In the SAME transaction: update lastMessage ONLY IF this message is current lastMessageId
    if (chatData.lastMessageId === messageId) {
      transaction.update(chatRef, {
        lastMessage: 'This message was deleted',
      });
    }

    return { success: true };
  });
});

module.exports = {
  createChat,
  sendMessage,
  editMessageText,
  deleteMessage,
  // Exported for domain & boundary unit testing
  setClockForTesting,
  getUtcTodayKey,
  isEditWindowEligible,
  checkUserBlockState,
  ONE_HOUR_MS,
};
