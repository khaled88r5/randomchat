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

describe('RandomChat Firestore Security Rules Tests', function () {
  this.timeout(20000);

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

  // Helper contexts
  const getContext = (uid) =>
    uid ? testEnv.authenticatedContext(uid) : testEnv.unauthenticatedContext();
  const getDb = (uid) => getContext(uid).firestore();

  describe('1. Message Editing Window & Authorization', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_1';

    beforeEach(async () => {
      // Seed a valid chat between user_a and user_b
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          participantNames: { user_a: 'Alice', user_b: 'Bob' },
          participantPhotos: { user_a: null, user_b: null },
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          lastMessage: 'Original text',
          lastTimestamp: Timestamp.now(),
        });
      });
    });

    it('A can edit A text before 1-hour boundary (e.g. 10m ago), including repeated edits', async () => {
      // Seed message created 10 minutes ago
      const tenMinsAgo = Timestamp.fromMillis(Date.now() - 10 * 60 * 1000);
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: tenMinsAgo,
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });

      const dbA = getDb('user_a');
      const msgRefA = doc(dbA, 'chats', chatId, 'messages', messageId);

      // First edit
      await assertSucceeds(
        updateDoc(msgRefA, {
          text: 'First edit text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Second (repeated) edit within the same window
      await assertSucceeds(
        updateDoc(msgRefA, {
          text: 'Second edit text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('A cannot edit at or after 1 hour (e.g. 61 minutes ago)', async () => {
      // Seed message created 61 minutes ago
      const sixtyOneMinsAgo = Timestamp.fromMillis(Date.now() - 61 * 60 * 1000);
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: sixtyOneMinsAgo,
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });

      const dbA = getDb('user_a');
      const msgRefA = doc(dbA, 'chats', chatId, 'messages', messageId);

      await assertFails(
        updateDoc(msgRefA, {
          text: 'Expired edit attempt',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('A cannot manipulate device clock or forge createdAt/editedAt timestamps', async () => {
      const tenMinsAgo = Timestamp.fromMillis(Date.now() - 10 * 60 * 1000);
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: tenMinsAgo,
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });

      const dbA = getDb('user_a');
      const msgRefA = doc(dbA, 'chats', chatId, 'messages', messageId);

      // Attempting to forge createdAt to bypass window
      await assertFails(
        updateDoc(msgRefA, {
          text: 'Forging createdAt',
          createdAt: serverTimestamp(),
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Attempting to pass a client-supplied timestamp instead of serverTimestamp for editedAt
      await assertFails(
        updateDoc(msgRefA, {
          text: 'Client timestamp for editedAt',
          editedAt: Timestamp.fromDate(new Date()),
          isEdited: true,
        })
      );
    });

    it('Recipient B and unrelated user C cannot edit A text or sender metadata', async () => {
      const tenMinsAgo = Timestamp.fromMillis(Date.now() - 10 * 60 * 1000);
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: tenMinsAgo,
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });

      const dbB = getDb('user_b');
      const dbC = getDb('user_c');
      const dbUnauth = getDb(null);

      // Recipient B cannot edit text
      await assertFails(
        updateDoc(doc(dbB, 'chats', chatId, 'messages', messageId), {
          text: 'B editing A text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Non-member C cannot edit text
      await assertFails(
        updateDoc(doc(dbC, 'chats', chatId, 'messages', messageId), {
          text: 'C editing A text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Unauthenticated cannot edit text
      await assertFails(
        updateDoc(doc(dbUnauth, 'chats', chatId, 'messages', messageId), {
          text: 'Unauth editing A text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('Nonmembers cannot read messages', async () => {
      const dbC = getDb('user_c');
      const dbUnauth = getDb(null);

      await assertFails(getDoc(doc(dbC, 'chats', chatId, 'messages', messageId)));
      await assertFails(getDoc(doc(dbUnauth, 'chats', chatId, 'messages', messageId)));
    });

    it('Rejects mixed-field edits, unauthorized fields, empty text, oversized text, and media edits', async () => {
      const tenMinsAgo = Timestamp.fromMillis(Date.now() - 10 * 60 * 1000);
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Original text',
          createdAt: tenMinsAgo,
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
        // Media message
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_media'), {
          senderId: 'user_a',
          text: '',
          mediaUrl: 'data:image/jpeg;base64,xxxx',
          createdAt: tenMinsAgo,
          seen: false,
          reactions: {},
          audioUrl: null,
        });
      });

      const dbA = getDb('user_a');
      const msgRef = doc(dbA, 'chats', chatId, 'messages', messageId);

      // Smuggling seen or reactions into text edit
      await assertFails(
        updateDoc(msgRef, {
          text: 'Edited text',
          editedAt: serverTimestamp(),
          isEdited: true,
          seen: true,
        })
      );

      // Smuggling arbitrary field
      await assertFails(
        updateDoc(msgRef, {
          text: 'Edited text',
          editedAt: serverTimestamp(),
          isEdited: true,
          extraField: 'hacked',
        })
      );

      // Empty text
      await assertFails(
        updateDoc(msgRef, {
          text: '   ',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Oversized text (>2000 chars)
      await assertFails(
        updateDoc(msgRef, {
          text: 'A'.repeat(2001),
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Trying to edit a media message text
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_media'), {
          text: 'Adding text to media message',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('Safely handles legacy messages with missing/invalid timestamps by denying edit', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_legacy_string'), {
          senderId: 'user_a',
          text: 'Legacy string timestamp',
          createdAt: '2026-01-01T00:00:00Z', // string, not timestamp
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_legacy_none'), {
          senderId: 'user_a',
          text: 'Legacy missing timestamp',
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });

      const dbA = getDb('user_a');

      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_legacy_string'), {
          text: 'Edited text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_legacy_none'), {
          text: 'Edited text',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });
  });

  describe('2. Chat Membership & Metadata Authorization', () => {
    const chatId = 'chat_ab';

    beforeEach(async () => {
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

    it('Neither participant can add or replace members of an existing chat', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');

      // A adding C
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          participants: ['user_a', 'user_b', 'user_c'],
        })
      );

      // B replacing A with C
      await assertFails(
        updateDoc(doc(dbB, 'chats', chatId), {
          participants: ['user_c', 'user_b'],
        })
      );
    });

    it('Consent direction: A can grant allowMedia_user_b, but CANNOT grant allowMedia_user_a to self', async () => {
      const dbA = getDb('user_a');

      // A granting permission to B -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowMedia_user_b: true,
        })
      );

      // A granting permission to A (themselves) -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          allowMedia_user_a: true,
        })
      );
    });

    it('Typing status: A can only set own typing status', async () => {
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

    it('Per-user hiding and blocking: A can only affect their own UID in deletedBy/blockedBy', async () => {
      const dbA = getDb('user_a');

      // A hiding chat for self -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          deletedBy: ['user_a'],
        })
      );

      // A attempting to hide chat for B -> DENIED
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

      // A attempting to block for B -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          blockedBy: ['user_b'],
        })
      );
    });
  });

  describe('3. Message Deletion & Reconstruction Prevention', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_a1';

    beforeEach(async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'A message',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });
    });

    it('Recipient B cannot delete A message', async () => {
      const dbB = getDb('user_b');
      await assertFails(deleteDoc(doc(dbB, 'chats', chatId, 'messages', messageId)));
    });

    it('Sender A can delete own message', async () => {
      const dbA = getDb('user_a');
      await assertSucceeds(deleteDoc(doc(dbA, 'chats', chatId, 'messages', messageId)));
    });

    it('B cannot recreate A message to replace history', async () => {
      const dbB = getDb('user_b');
      // B attempting to create a message with senderId: user_a
      await assertFails(
        setDoc(doc(dbB, 'chats', chatId, 'messages', 'msg_fake'), {
          senderId: 'user_a',
          text: 'Falsified history',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });
  });

  describe('4. Reactions and Read Receipts', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_1';

    beforeEach(async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'Hello Bob',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: { user_b: '👍' },
          mediaUrl: null,
          audioUrl: null,
        });
      });
    });

    it('A can only add/remove own reaction, cannot alter B reaction', async () => {
      const dbA = getDb('user_a');
      const msgRefA = doc(dbA, 'chats', chatId, 'messages', messageId);

      // A adding own reaction -> ALLOWED
      await assertSucceeds(
        updateDoc(msgRefA, {
          reactions: { user_b: '👍', user_a: '❤️' },
        })
      );

      // A attempting to remove B's reaction -> DENIED
      await assertFails(
        updateDoc(msgRefA, {
          reactions: { user_a: '❤️' },
        })
      );
    });

    it('Read receipts: recipient B can set seen: true, but cannot revert to false; sender A cannot set seen', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');
      const msgRefA = doc(dbA, 'chats', chatId, 'messages', messageId);
      const msgRefB = doc(dbB, 'chats', chatId, 'messages', messageId);

      // Sender A marking seen -> DENIED
      await assertFails(
        updateDoc(msgRefA, {
          seen: true,
        })
      );

      // Recipient B marking seen -> ALLOWED
      await assertSucceeds(
        updateDoc(msgRefB, {
          seen: true,
        })
      );

      // Recipient B reverting seen from true back to false -> DENIED
      await assertFails(
        updateDoc(msgRefB, {
          seen: false,
        })
      );
    });
  });

  describe('5. User Profiles, Moderation, and Reports', () => {
    it('Cannot create user profile with inflated quotas or false moderation flags', async () => {
      const dbA = getDb('user_a');

      // Attempting to create profile with reportCount: 5 or quotaBonus: 100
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

      // Clean profile creation -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'users', 'user_a'), {
          uid: 'user_a',
          displayName: 'Alice',
          isReported: false,
          reportCount: 0,
        })
      );
    });

    it('Direct client writes cannot modify reportCount or isReported', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'users', 'user_b'), {
          uid: 'user_b',
          displayName: 'Bob',
          reportCount: 2,
          isReported: false,
        });
      });

      const dbA = getDb('user_a');
      const dbB = getDb('user_b');

      // Attacker A incrementing B's reportCount directly -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'users', 'user_b'), {
          reportCount: 10,
          isReported: true,
        })
      );

      // Owner B resetting own reportCount or isReported -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          reportCount: 0,
        })
      );
    });

    it('Reports collection: authenticated user can submit validated report, cannot read/edit/delete', async () => {
      const dbA = getDb('user_a');

      // Valid report against B -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          details: 'Inappropriate language',
          createdAt: serverTimestamp(),
        })
      );

      // Reporting oneself -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_user_a'), {
          reporterUid: 'user_a',
          reportedUid: 'user_a',
          reason: 'Self report',
          createdAt: serverTimestamp(),
        })
      );

      // Reading reports -> DENIED
      await assertFails(getDoc(doc(dbA, 'reports', 'user_a_user_b')));
    });
  });

  describe('6. Legitimate Workflows (Chat Creation, Sending, Hiding)', () => {
    it('Legitimate 1-to-1 chat creation succeeds', async () => {
      const dbA = getDb('user_a');
      await assertSucceeds(
        setDoc(doc(dbA, 'chats', 'new_chat_1'), {
          participants: ['user_a', 'user_b'],
          participantNames: { user_a: 'Alice', user_b: 'Bob' },
          participantPhotos: { user_a: null, user_b: null },
          creatorId: 'user_a',
          source: 'random',
          lastMessage: null,
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          deletedBy: [],
          blockedBy: [],
        })
      );
    });

    it('Legitimate message send and chat preview update succeeds', async () => {
      const chatId = 'chat_send_test';
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId), {
          participants: ['user_a', 'user_b'],
          participantNames: { user_a: 'Alice', user_b: 'Bob' },
          participantPhotos: { user_a: null, user_b: null },
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          lastMessage: null,
          lastTimestamp: Timestamp.now(),
        });
      });

      const dbA = getDb('user_a');
      // Create message
      await assertSucceeds(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_send_1'), {
          senderId: 'user_a',
          text: 'Hello Bob!',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        })
      );

      // Update chat metadata on send
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Hello Bob!',
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          deletedBy: [],
          isTyping_user_a: false,
          unreadCount_user_b: 1,
        })
      );
    });
  });
});
