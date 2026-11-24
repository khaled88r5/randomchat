process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8088';
process.env.GCLOUD_PROJECT = 'caht-app-1509e';

const assert = require('assert');
const path = require('path');
const admin = require(path.resolve(__dirname, '../../functions/node_modules/firebase-admin'));

// Import functions and domain helpers
const {
  createChat,
  sendMessage,
  editMessageText,
  deleteMessage,
  setClockForTesting,
  getUtcTodayKey,
  isEditWindowEligible,
  checkUserBlockState,
  ONE_HOUR_MS,
} = require('../../functions/index.js');

const db = admin.firestore();

// Helper to invoke onCall functions with simulated context
async function invokeCallable(fn, data, auth) {
  const context = { auth };
  if (typeof fn.run === 'function') {
    return fn.run(data, context);
  }
  return fn(data, context);
}

describe('RandomChat Trusted Backend & Callable Functions Tests', function () {
  this.timeout(20000);

  // ──────────────────────────────────────────────────────────
  // A. Domain Logic & Time-Boundary Tests (Injectable Clock)
  // ──────────────────────────────────────────────────────────
  describe('A. Domain Logic & Exact Time-Boundary Unit Tests', () => {
    afterEach(() => {
      setClockForTesting(() => Date.now()); // Reset clock
    });

    it('Exact 1-hour time boundary: createdAt + 3599.999s ALLOWED, createdAt + 3600.000s DENIED, createdAt + 3600.001s DENIED', () => {
      const createdAt = 1000000000; // Fixed timestamp reference

      // 1 millisecond before boundary (3599.999s) -> ALLOWED
      const justBeforeBoundary = createdAt + ONE_HOUR_MS - 1;
      assert.strictEqual(
        isEditWindowEligible(createdAt, justBeforeBoundary),
        true,
        'Should be eligible strictly before 1-hour instant'
      );

      // Exactly at the boundary instant (3600.000s) -> DENIED
      const exactBoundary = createdAt + ONE_HOUR_MS;
      assert.strictEqual(
        isEditWindowEligible(createdAt, exactBoundary),
        false,
        'Should be denied at the exact 1-hour instant'
      );

      // 1 millisecond after boundary (3600.001s) -> DENIED
      const justAfterBoundary = createdAt + ONE_HOUR_MS + 1;
      assert.strictEqual(
        isEditWindowEligible(createdAt, justAfterBoundary),
        false,
        'Should be denied after the 1-hour instant'
      );

      // Repeated edits within the same window -> ALLOWED
      assert.strictEqual(isEditWindowEligible(createdAt, createdAt + 1000), true);
      assert.strictEqual(isEditWindowEligible(createdAt, createdAt + 60000), true);
      assert.strictEqual(isEditWindowEligible(createdAt, createdAt + 1800000), true);

      // Clock tampering (current time before creation time) -> DENIED
      assert.strictEqual(
        isEditWindowEligible(createdAt, createdAt - 1000),
        false,
        'Should deny future/tampered timestamps'
      );

      // Invalid timestamp types -> DENIED
      assert.strictEqual(isEditWindowEligible(null, exactBoundary), false);
      assert.strictEqual(isEditWindowEligible(undefined, exactBoundary), false);
      assert.strictEqual(isEditWindowEligible('invalid', exactBoundary), false);
    });

    it('Authoritative UTC day key formats YYYY-MM-DD and handles midnight transition', () => {
      // 2026-11-24 23:59:59.999 UTC
      const beforeMidnight = new Date('2026-11-24T23:59:59.999Z').getTime();
      assert.strictEqual(getUtcTodayKey(beforeMidnight), '2026-11-24');

      // 2026-11-25 00:00:00.000 UTC
      const atMidnight = new Date('2026-11-25T00:00:00.000Z').getTime();
      assert.strictEqual(getUtcTodayKey(atMidnight), '2026-11-25');
    });

    it('User block state helper rejects blocked pairings', () => {
      // Neither blocked -> no error
      assert.doesNotThrow(() => {
        checkUserBlockState('user_a', 'user_b', [], []);
      });

      // Caller blocked target -> throws
      assert.throws(() => {
        checkUserBlockState('user_a', 'user_b', ['user_b'], []);
      }, /You have blocked this user/);

      // Target blocked caller -> throws
      assert.throws(() => {
        checkUserBlockState('user_a', 'user_b', [], ['user_a']);
      }, /This user has blocked you/);
    });
  });

  // ──────────────────────────────────────────────────────────
  // B. Callable Functions End-to-End Tests with Emulator
  // ──────────────────────────────────────────────────────────
  describe('B. Callable Functions End-to-End Workflows', () => {
    beforeEach(async () => {
      // Clear Firestore collections
      const collections = ['chats', 'users', 'reports'];
      for (const col of collections) {
        const snap = await db.collection(col).get();
        for (const doc of snap.docs) {
          // Delete messages subcollection
          if (col === 'chats') {
            const msgs = await doc.ref.collection('messages').get();
            for (const m of msgs.docs) await m.ref.delete();
          }
          await doc.ref.delete();
        }
      }

      // Seed standard users
      await db.collection('users').doc('user_a').set({
        uid: 'user_a',
        displayName: 'Alice',
        photoUrl: 'https://example.com/alice.jpg',
        quotaDate: getUtcTodayKey(),
        quotaUsed: 0,
        quotaBonus: 0,
        blockedUids: [],
      });

      await db.collection('users').doc('user_b').set({
        uid: 'user_b',
        displayName: 'Bob',
        photoUrl: null,
        quotaDate: getUtcTodayKey(),
        quotaUsed: 0,
        quotaBonus: 0,
        blockedUids: [],
      });
    });

    afterEach(() => {
      setClockForTesting(null);
    });

    // ── 1. createChat Callable ──
    describe('createChat callable', () => {
      it('creates new conversation and deducts quota atomically', async () => {
        const res = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );

        assert.ok(res.chatId, 'chatId should be returned');
        assert.strictEqual(res.isExisting, false, 'isExisting should be false for new chat');

        // Verify chat doc in Firestore
        const chatDoc = await db.collection('chats').doc(res.chatId).get();
        assert.ok(chatDoc.exists);
        assert.deepStrictEqual(chatDoc.data().participants, ['user_a', 'user_b']);
        assert.strictEqual(chatDoc.data().creatorId, 'user_a');
        assert.strictEqual(chatDoc.data().source, 'random');

        // Verify quota deduction (quotaUsed should now be 1)
        const callerDoc = await db.collection('users').doc('user_a').get();
        assert.strictEqual(callerDoc.data().quotaUsed, 1);
      });

      it('reused active random conversation returns existing chatId WITHOUT consuming quota again', async () => {
        // First create
        const first = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );
        assert.strictEqual(first.isExisting, false);

        // Verify quota is 1
        let callerDoc = await db.collection('users').doc('user_a').get();
        assert.strictEqual(callerDoc.data().quotaUsed, 1);

        // Second create with same pair
        const second = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );
        assert.strictEqual(second.chatId, first.chatId, 'Should return the same chatId');
        assert.strictEqual(second.isExisting, true, 'isExisting should be true on reuse');

        // Verify quota was NOT deducted again (still 1)
        callerDoc = await db.collection('users').doc('user_a').get();
        assert.strictEqual(callerDoc.data().quotaUsed, 1, 'Quota must NOT be charged on reuse');
      });

      it('throws resource-exhausted when daily quota is exhausted', async () => {
        // Set user_a's quotaUsed to 5 (exhausted)
        await db.collection('users').doc('user_a').update({
          quotaUsed: 5,
          quotaBonus: 0,
        });

        await assert.rejects(
          async () => {
            await invokeCallable(
              createChat,
              { targetUid: 'user_b', source: 'id' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'resource-exhausted'
        );
      });

      it('rejects chat creation between users who have blocked each other', async () => {
        await db.collection('users').doc('user_b').update({
          blockedUids: ['user_a'],
        });

        await assert.rejects(
          async () => {
            await invokeCallable(
              createChat,
              { targetUid: 'user_b', source: 'random' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'failed-precondition'
        );
      });
    });

    // ── 2. sendMessage Callable ──
    describe('sendMessage callable', () => {
      let chatId;

      beforeEach(async () => {
        const res = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );
        chatId = res.chatId;
      });

      it('creates message and metadata atomically; updates unread count and preview', async () => {
        const res = await invokeCallable(
          sendMessage,
          {
            chatId,
            messageId: 'msg_send_1',
            text: 'Hello Bob!',
          },
          { uid: 'user_a' }
        );

        assert.strictEqual(res.success, true);
        assert.strictEqual(res.isDuplicate, false);

        // Verify message doc
        const msgDoc = await db.collection('chats').doc(chatId).collection('messages').doc('msg_send_1').get();
        assert.ok(msgDoc.exists);
        assert.strictEqual(msgDoc.data().senderId, 'user_a');
        assert.strictEqual(msgDoc.data().text, 'Hello Bob!');
        assert.strictEqual(msgDoc.data().seen, false);

        // Verify chat metadata
        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessage, 'Hello Bob!');
        assert.strictEqual(chatDoc.data().lastMessageId, 'msg_send_1');
        assert.deepStrictEqual(chatDoc.data().unreadBy, ['user_b']);
        assert.strictEqual(chatDoc.data().unreadCount_user_b, 1);
      });

      it('two consecutive identical text sends succeed with distinct IDs and correct unread increments', async () => {
        // Send 1
        await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_identical_1', text: 'Identical message' },
          { uid: 'user_a' }
        );

        // Send 2 (consecutive identical text with distinct messageId)
        await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_identical_2', text: 'Identical message' },
          { uid: 'user_a' }
        );

        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessage, 'Identical message');
        assert.strictEqual(chatDoc.data().lastMessageId, 'msg_identical_2');
        assert.strictEqual(chatDoc.data().unreadCount_user_b, 2);
      });

      it('idempotent retry with same messageId and payload does not duplicate message or unread counter', async () => {
        // First send
        const first = await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_retry_1', text: 'Network retry test' },
          { uid: 'user_a' }
        );
        assert.strictEqual(first.isDuplicate, false);

        let chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().unreadCount_user_b, 1);

        // Repeated send with same ID (network retry / reconnect)
        const second = await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_retry_1', text: 'Network retry test' },
          { uid: 'user_a' }
        );
        assert.strictEqual(second.isDuplicate, true, 'Retry must be flagged as duplicate');

        // Unread counter must NOT be incremented again (still 1)
        chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().unreadCount_user_b, 1);
      });

      it('reusing same messageId with different payload is rejected with already-exists', async () => {
        await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_reuse_1', text: 'Initial payload' },
          { uid: 'user_a' }
        );

        await assert.rejects(
          async () => {
            await invokeCallable(
              sendMessage,
              { chatId, messageId: 'msg_reuse_1', text: 'Tampered different payload' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'already-exists'
        );
      });

      it('enforces media and voice consent before allowing photo or audio send', async () => {
        // Sending photo without consent -> DENIED
        await assert.rejects(
          async () => {
            await invokeCallable(
              sendMessage,
              {
                chatId,
                messageId: 'msg_photo_1',
                mediaUrl: 'data:image/jpeg;base64,xxxx',
              },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'permission-denied'
        );

        // Recipient B grants photo consent to A
        await db.collection('chats').doc(chatId).update({
          allowMedia_user_a: true,
        });

        // Now sending photo -> SUCCEEDS
        const photoRes = await invokeCallable(
          sendMessage,
          {
            chatId,
            messageId: 'msg_photo_1',
            mediaUrl: 'data:image/jpeg;base64,xxxx',
          },
          { uid: 'user_a' }
        );
        assert.strictEqual(photoRes.success, true);

        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessage, '📷 Photo');
      });

      it('rejects sending messages when chat is blocked', async () => {
        await db.collection('chats').doc(chatId).update({
          blockedBy: ['user_b'],
        });

        await assert.rejects(
          async () => {
            await invokeCallable(
              sendMessage,
              { chatId, messageId: 'msg_blocked', text: 'Should fail' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'failed-precondition'
        );
      });
    });

    // ── 3. editMessageText Callable ──
    describe('editMessageText callable', () => {
      let chatId;
      const messageId = 'msg_to_edit';

      beforeEach(async () => {
        const res = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );
        chatId = res.chatId;

        await invokeCallable(
          sendMessage,
          { chatId, messageId, text: 'Original message text' },
          { uid: 'user_a' }
        );
      });

      it('sender can edit text within 1 hour; updates message and preview', async () => {
        const res = await invokeCallable(
          editMessageText,
          { chatId, messageId, newText: 'Edited message text' },
          { uid: 'user_a' }
        );
        assert.strictEqual(res.success, true);

        // Verify message doc
        const msgDoc = await db.collection('chats').doc(chatId).collection('messages').doc(messageId).get();
        assert.strictEqual(msgDoc.data().text, 'Edited message text');
        assert.strictEqual(msgDoc.data().isEdited, true);
        assert.ok(msgDoc.data().editedAt);

        // Verify chat preview was updated because messageId was lastMessageId
        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessage, 'Edited message text');
      });

      it('repeated edits within 1 hour succeed', async () => {
        await invokeCallable(
          editMessageText,
          { chatId, messageId, newText: 'First edit' },
          { uid: 'user_a' }
        );
        await invokeCallable(
          editMessageText,
          { chatId, messageId, newText: 'Second edit' },
          { uid: 'user_a' }
        );

        const msgDoc = await db.collection('chats').doc(chatId).collection('messages').doc(messageId).get();
        assert.strictEqual(msgDoc.data().text, 'Second edit');
      });

      it('denies edit at or after 1 hour using injectable clock', async () => {
        // Fast-forward clock by 1 hour + 1 second
        const msgDoc = await db.collection('chats').doc(chatId).collection('messages').doc(messageId).get();
        const createdMs = msgDoc.data().createdAt.toMillis();
        setClockForTesting(() => createdMs + ONE_HOUR_MS + 1000);

        await assert.rejects(
          async () => {
            await invokeCallable(
              editMessageText,
              { chatId, messageId, newText: 'Expired edit attempt' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'deadline-exceeded'
        );
      });

      it('denies recipient or other user editing sender message', async () => {
        await assert.rejects(
          async () => {
            await invokeCallable(
              editMessageText,
              { chatId, messageId, newText: 'Attacker edit' },
              { uid: 'user_b' }
            );
          },
          (err) => err.code === 'permission-denied'
        );
      });

      it('race condition prevention: editing older message does NOT overwrite newer message preview', async () => {
        // Send a second, newer message
        await invokeCallable(
          sendMessage,
          { chatId, messageId: 'msg_newer', text: 'Latest message text' },
          { uid: 'user_a' }
        );

        // Now edit the OLDER message msg_to_edit
        await invokeCallable(
          editMessageText,
          { chatId, messageId, newText: 'Older message edited' },
          { uid: 'user_a' }
        );

        // Chat preview must REMAIN 'Latest message text' and NOT be overwritten by older message!
        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessageId, 'msg_newer');
        assert.strictEqual(chatDoc.data().lastMessage, 'Latest message text');
      });
    });

    // ── 4. deleteMessage Callable ──
    describe('deleteMessage callable (Tombstone)', () => {
      let chatId;
      const messageId = 'msg_to_delete';

      beforeEach(async () => {
        const res = await invokeCallable(
          createChat,
          { targetUid: 'user_b', source: 'random' },
          { uid: 'user_a' }
        );
        chatId = res.chatId;

        await invokeCallable(
          sendMessage,
          { chatId, messageId, text: 'Will be deleted' },
          { uid: 'user_a' }
        );
      });

      it('sender soft-deletes message; clears sensitive content and updates preview', async () => {
        const res = await invokeCallable(
          deleteMessage,
          { chatId, messageId },
          { uid: 'user_a' }
        );
        assert.strictEqual(res.success, true);

        // Message doc is tombstoned
        const msgDoc = await db.collection('chats').doc(chatId).collection('messages').doc(messageId).get();
        assert.strictEqual(msgDoc.data().isDeleted, true);
        assert.strictEqual(msgDoc.data().text, '');
        assert.strictEqual(msgDoc.data().mediaUrl, null);
        assert.strictEqual(msgDoc.data().audioUrl, null);

        // Chat preview is updated
        const chatDoc = await db.collection('chats').doc(chatId).get();
        assert.strictEqual(chatDoc.data().lastMessage, 'This message was deleted');
      });

      it('other user cannot delete sender message', async () => {
        await assert.rejects(
          async () => {
            await invokeCallable(
              deleteMessage,
              { chatId, messageId },
              { uid: 'user_b' }
            );
          },
          (err) => err.code === 'permission-denied'
        );
      });

      it('tombstoned message cannot be edited or resurrected', async () => {
        // Delete message
        await invokeCallable(deleteMessage, { chatId, messageId }, { uid: 'user_a' });

        // Attempting to edit deleted message -> DENIED
        await assert.rejects(
          async () => {
            await invokeCallable(
              editMessageText,
              { chatId, messageId, newText: 'Resurrected edit' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'failed-precondition'
        );

        // Attempting to re-send under same messageId -> DENIED
        await assert.rejects(
          async () => {
            await invokeCallable(
              sendMessage,
              { chatId, messageId, text: 'Resurrected send' },
              { uid: 'user_a' }
            );
          },
          (err) => err.code === 'failed-precondition'
        );
      });
    });
  });
});
