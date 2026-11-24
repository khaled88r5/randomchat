const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');
const fs = require('fs');
const path = require('path');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  serverTimestamp,
  Timestamp,
} = require('firebase/firestore');

const PROJECT_ID = 'caht-app-1509e';
const RULES_PATH = path.resolve(__dirname, '../../firestore.rules');

describe('RandomChat Firestore Security Rules Tests (Trusted Backend Model)', function () {
  this.timeout(25000);

  let testEnv;

  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        rules: fs.readFileSync(RULES_PATH, 'utf8'),
        host: '127.0.0.1',
        port: 8088,
      },
    });
  });

  after(async () => {
    if (testEnv) {
      await testEnv.cleanup();
    }
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  const getContext = (uid) =>
    uid ? testEnv.authenticatedContext(uid) : testEnv.unauthenticatedContext();
  const getDb = (uid) => getContext(uid).firestore();

  async function seedUsers() {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const adminDb = context.firestore();
      await setDoc(doc(adminDb, 'users', 'user_a'), {
        uid: 'user_a',
        displayName: 'Alice',
        isReported: false,
        reportCount: 0,
        quotaBonus: 0,
        quotaUsed: 0,
        streakDays: 0,
        blockedUids: [],
      });
      await setDoc(doc(adminDb, 'users', 'user_b'), {
        uid: 'user_b',
        displayName: 'Bob',
        isReported: false,
        reportCount: 0,
        quotaBonus: 0,
        quotaUsed: 0,
        streakDays: 0,
        blockedUids: [],
      });
      await setDoc(doc(adminDb, 'users', 'user_c'), {
        uid: 'user_c',
        displayName: 'Charlie',
        isReported: false,
        reportCount: 0,
        quotaBonus: 0,
        quotaUsed: 0,
        streakDays: 0,
        blockedUids: [],
      });
    });
  }

  describe('1. Direct Client Message Writes Are Explicitly Forbidden (Must Use Callables)', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_1';

    beforeEach(async () => {
      await seedUsers();
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          lastMessage: 'Hello',
          lastTimestamp: Timestamp.now(),
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
          isDeleted: false,
        });
      });
    });

    it('Direct client message creation is DENIED (allow create: if false)', async () => {
      const dbA = getDb('user_a');
      await assertFails(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_direct'), {
          senderId: 'user_a',
          text: 'Bypassing callable sendMessage',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });

    it('Direct client message text-edit is DENIED (must use editMessageText callable)', async () => {
      const dbA = getDb('user_a');
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          text: 'Directly edited text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('Direct client message soft-delete/tombstone is DENIED (must use deleteMessage callable)', async () => {
      const dbA = getDb('user_a');
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          isDeleted: true,
          deletedAt: serverTimestamp(),
          text: '',
        })
      );
    });

    it('Direct client message hard-delete is DENIED (allow delete: if false)', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');
      await assertFails(deleteDoc(doc(dbA, 'chats', chatId, 'messages', messageId)));
      await assertFails(deleteDoc(doc(dbB, 'chats', chatId, 'messages', messageId)));
    });

    it('Non-members cannot read messages', async () => {
      const dbC = getDb('user_c');
      const dbUnauth = getDb(null);
      await assertFails(getDoc(doc(dbC, 'chats', chatId, 'messages', messageId)));
      await assertFails(getDoc(doc(dbUnauth, 'chats', chatId, 'messages', messageId)));
    });

    it('Chat participants CAN read messages', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');
      await assertSucceeds(getDoc(doc(dbA, 'chats', chatId, 'messages', messageId)));
      await assertSucceeds(getDoc(doc(dbB, 'chats', chatId, 'messages', messageId)));
    });
  });

  describe('2. Direct Client Chat Creation & Derived Preview Writes Are Explicitly Forbidden', () => {
    const chatId = 'chat_ab';

    beforeEach(async () => {
      await seedUsers();
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          lastMessage: 'Hello',
          lastTimestamp: Timestamp.now(),
        });
      });
    });

    it('Direct client chat creation is DENIED (allow create: if false; must use createChat callable)', async () => {
      const dbA = getDb('user_a');
      await assertFails(
        setDoc(doc(dbA, 'chats', 'direct_chat_id'), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
        })
      );
    });

    it('Direct client writes to lastMessage, lastMessageId, lastTimestamp, or unreadCount are DENIED', async () => {
      const dbA = getDb('user_a');

      // Attempting to forge lastMessage preview directly
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Forged preview text',
          lastTimestamp: serverTimestamp(),
        })
      );

      // Attempting to spoof unreadCount directly
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          unreadCount_user_b: 99,
        })
      );
    });

    it('Participants cannot add, remove, or replace members of existing chat', async () => {
      const dbA = getDb('user_a');
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          participants: ['user_a', 'user_b', 'user_c'],
        })
      );
    });
  });

  describe('3. Legitimate Client Per-User Operations Continue To Function', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_1';

    beforeEach(async () => {
      await seedUsers();
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          unreadBy: ['user_b'],
          unreadCount_user_b: 3,
          lastMessage: 'Hello Bob',
          lastTimestamp: Timestamp.now(),
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Hello Bob',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
          isDeleted: false,
        });
      });
    });

    it('Read receipts: recipient B can set seen: true; sender A cannot; reverting to false is DENIED', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');
      const msgRef = doc(dbB, 'chats', chatId, 'messages', messageId);

      // Sender A cannot mark seen
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          seen: true,
        })
      );

      // Recipient B marks seen -> ALLOWED
      await assertSucceeds(
        updateDoc(msgRef, {
          seen: true,
        })
      );

      // Reverting to false -> DENIED
      await assertFails(
        updateDoc(msgRef, {
          seen: false,
        })
      );
    });

    it('Reactions: participant can add/toggle own reaction, but CANNOT modify other user reaction', async () => {
      const dbB = getDb('user_b');
      const msgRef = doc(dbB, 'chats', chatId, 'messages', messageId);

      // User B adds own reaction -> ALLOWED
      await assertSucceeds(
        updateDoc(msgRef, {
          reactions: { user_b: '❤️' },
        })
      );

      // User A adds own reaction alongside B -> ALLOWED
      const dbA = getDb('user_a');
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          reactions: { user_b: '❤️', user_a: '👍' },
        })
      );

      // User A removing B reaction -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          reactions: { user_a: '👍' },
        })
      );
    });

    it('Typing status: participant can update own typing status, but CANNOT set other participant typing', async () => {
      const dbA = getDb('user_a');

      // A setting A's typing -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          isTyping_user_a: true,
          typingAt_user_a: serverTimestamp(),
        })
      );

      // A setting B's typing -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          isTyping_user_b: true,
          typingAt_user_b: serverTimestamp(),
        })
      );
    });

    it('Consent direction: A can grant allowMedia_user_b and allowVoice_user_b, but CANNOT grant to self', async () => {
      const dbA = getDb('user_a');

      // A granting consent to B -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowMedia_user_b: true,
        })
      );
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowVoice_user_b: true,
        })
      );

      // A granting consent to A (themselves) -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowMedia_user_a: true,
        })
      );
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowVoice_user_a: true,
        })
      );
    });

    it('Per-user hiding and blocking: caller can only modify their own UID in deletedBy/blockedBy', async () => {
      const dbA = getDb('user_a');

      // A hiding chat for self -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          deletedBy: ['user_a'],
        })
      );

      // A trying to hide for B -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          deletedBy: ['user_b'],
        })
      );

      // A blocking for self -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          blockedBy: ['user_a'],
        })
      );

      // A trying to block for B -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          blockedBy: ['user_b'],
        })
      );
    });

    it('Mark as read: caller zeroes own unreadCount and removes self from unreadBy', async () => {
      const dbB = getDb('user_b');
      const dbA = getDb('user_a');

      // A trying to zero B unreadCount -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          unreadBy: [],
          unreadCount_user_b: 0,
        })
      );

      // B zeroing own unreadCount -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbB, 'chats', chatId), {
          unreadBy: [],
          unreadCount_user_b: 0,
        })
      );
    });
  });

  describe('4. User Profiles, Quotas, Moderation & Privacy', () => {
    it('Cannot create user profile with inflated quotas or false moderation flags', async () => {
      const dbA = getDb('user_a');

      await assertFails(
        setDoc(doc(dbA, 'users', 'user_a'), {
          uid: 'user_a',
          displayName: 'Alice',
          reportCount: 5,
        })
      );

      await assertFails(
        setDoc(doc(dbA, 'users', 'user_a'), {
          uid: 'user_a',
          displayName: 'Alice',
          quotaBonus: 100,
        })
      );

      // Clean profile -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'users', 'user_a'), {
          uid: 'user_a',
          displayName: 'Alice',
          isReported: false,
          reportCount: 0,
          quotaBonus: 0,
          quotaUsed: 0,
          streakDays: 0,
        })
      );
    });

    it('Direct client writes cannot modify protected quota/streak/moderation fields', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'users', 'user_b'), {
          uid: 'user_b',
          displayName: 'Bob',
          reportCount: 2,
          isReported: false,
          quotaBonus: 0,
          quotaUsed: 3,
          quotaDate: '2026-11-24',
          streakDays: 1,
        });
      });

      const dbB = getDb('user_b');

      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          quotaBonus: 10,
        })
      );

      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          quotaUsed: 0,
        })
      );

      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          streakDays: 20,
        })
      );

      // Legitimate profile fields (displayName, status) -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          displayName: 'Bob The Builder',
          status: 'Available to chat',
        })
      );
    });

    it('Private user subcollection: owner can access private account data, other users are DENIED', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');

      await assertSucceeds(
        setDoc(doc(dbA, 'users', 'user_a', 'private', 'account'), {
          email: 'alice@example.com',
          createdAt: serverTimestamp(),
        })
      );

      await assertSucceeds(getDoc(doc(dbA, 'users', 'user_a', 'private', 'account')));
      await assertFails(getDoc(doc(dbB, 'users', 'user_a', 'private', 'account')));
    });
  });

  describe('5. Reports Deduplication & Safe Lifecycle', () => {
    beforeEach(async () => {
      await seedUsers();
    });

    it('Enforces 1 report per reporterUid_reportedUid pair with exact document ID format', async () => {
      const dbA = getDb('user_a');

      await assertSucceeds(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          details: 'Inappropriate language',
          createdAt: serverTimestamp(),
        })
      );

      // Arbitrary docId -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'reports', 'arbitrary_report_123'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          createdAt: serverTimestamp(),
        })
      );
    });

    it('Requires target user existence and denies reporting oneself', async () => {
      const dbA = getDb('user_a');

      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_nonexistent'), {
          reporterUid: 'user_a',
          reportedUid: 'nonexistent',
          reason: 'Spam',
          createdAt: serverTimestamp(),
        })
      );

      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_user_a'), {
          reporterUid: 'user_a',
          reportedUid: 'user_a',
          reason: 'Self report',
          createdAt: serverTimestamp(),
        })
      );
    });

    it('Denies duplicate submission, reading, editing, or deleting reports', async () => {
      const dbA = getDb('user_a');

      await assertSucceeds(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          createdAt: serverTimestamp(),
        })
      );

      // Duplicate submission -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Second report',
          createdAt: serverTimestamp(),
        })
      );

      await assertFails(getDoc(doc(dbA, 'reports', 'user_a_user_b')));
      await assertFails(deleteDoc(doc(dbA, 'reports', 'user_a_user_b')));
    });
  });
});
