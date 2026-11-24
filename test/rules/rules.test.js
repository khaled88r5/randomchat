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

  // Helper contexts
  const getContext = (uid) =>
    uid ? testEnv.authenticatedContext(uid) : testEnv.unauthenticatedContext();
  const getDb = (uid) => getContext(uid).firestore();

  // Helper to seed users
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

  describe('1. Message Editing Window & Exact Boundary Authorization', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_1';

    beforeEach(async () => {
      await seedUsers();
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

    it('Exact boundary tests: createdAt + 3599s ALLOWED, createdAt + 3600s DENIED, createdAt + 3601s DENIED', async () => {
      const dbA = getDb('user_a');

      // Case 1: 3599 seconds ago (inside 1-hour window by 1 second) -> ALLOWED
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_3599'), {
          senderId: 'user_a',
          text: 'Message at 3599s ago',
          createdAt: Timestamp.fromMillis(Date.now() - 3599 * 1000),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_3599'), {
          text: 'Edited within boundary',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Case 2: 3600 seconds ago (exactly at 1 hour boundary) -> DENIED
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_3600'), {
          senderId: 'user_a',
          text: 'Message at 3600s ago',
          createdAt: Timestamp.fromMillis(Date.now() - 3600 * 1000),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_3600'), {
          text: 'Edited at exact boundary',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Case 3: 3601 seconds ago (1 second after 1 hour boundary) -> DENIED
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_3601'), {
          senderId: 'user_a',
          text: 'Message at 3601s ago',
          createdAt: Timestamp.fromMillis(Date.now() - 3601 * 1000),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
        });
      });
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_3601'), {
          text: 'Edited past boundary',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );
    });

    it('A cannot edit at or after 1 hour (e.g. 61 minutes ago)', async () => {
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
          createdAt: '2026-01-01T00:00:00Z',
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

  describe('2. Message Deletion & Reconstruction Prevention (Tombstones)', () => {
    const chatId = 'chat_ab';
    const messageId = 'msg_a1';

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
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', messageId), {
          senderId: 'user_a',
          text: 'A message',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
          isDeleted: false,
        });
      });
    });

    it('Hard delete of messages is strictly forbidden for all clients', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');

      // Sender A hard delete -> DENIED
      await assertFails(deleteDoc(doc(dbA, 'chats', chatId, 'messages', messageId)));

      // Recipient B hard delete -> DENIED
      await assertFails(deleteDoc(doc(dbB, 'chats', chatId, 'messages', messageId)));
    });

    it('Sender A can soft-delete (tombstone) own message; recipient B cannot soft-delete A message', async () => {
      const dbA = getDb('user_a');
      const dbB = getDb('user_b');

      // Recipient B attempting to tombstone A's message -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'chats', chatId, 'messages', messageId), {
          isDeleted: true,
          deletedAt: serverTimestamp(),
          text: '',
          mediaUrl: null,
          audioUrl: null,
        })
      );

      // Sender A tombstones own message -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId, 'messages', messageId), {
          isDeleted: true,
          deletedAt: serverTimestamp(),
          text: '',
          mediaUrl: null,
          audioUrl: null,
        })
      );
    });

    it('Cannot edit or un-tombstone a deleted message', async () => {
      // Mark as deleted in admin
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_deleted'), {
          senderId: 'user_a',
          text: '',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
          mediaUrl: null,
          audioUrl: null,
          isDeleted: true,
          deletedAt: Timestamp.now(),
        });
      });

      const dbA = getDb('user_a');
      const msgRef = doc(dbA, 'chats', chatId, 'messages', 'msg_deleted');

      // Attempting to edit text of deleted message -> DENIED
      await assertFails(
        updateDoc(msgRef, {
          text: 'Resurrected message',
          editedAt: serverTimestamp(),
          isEdited: true,
        })
      );

      // Attempting to un-delete (isDeleted: false) -> DENIED
      await assertFails(
        updateDoc(msgRef, {
          isDeleted: false,
        })
      );
    });

    it('B cannot recreate A message to replace history', async () => {
      const dbB = getDb('user_b');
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

  describe('3. Chat Membership, Consent & Metadata Authorization', () => {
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

    it('Mark as read: caller zeroes own unreadCount and removes self from unreadBy', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'chats', chatId), {
          unreadBy: ['user_b'],
          unreadCount_user_b: 3,
        });
      });

      const dbB = getDb('user_b');
      const dbA = getDb('user_a');

      // User A attempting to zero B's count -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          unreadBy: [],
          unreadCount_user_b: 0,
        })
      );

      // User B marking own chat as read -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbB, 'chats', chatId), {
          unreadBy: [],
          unreadCount_user_b: 0,
        })
      );
    });

    it('Message-send chat preview update requires authentic lastMessageId created by caller', async () => {
      // Seed message msg_from_a authored by user_a
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_from_a'), {
          senderId: 'user_a',
          text: 'Real message',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
        });
        await setDoc(doc(adminDb, 'chats', chatId, 'messages', 'msg_from_b'), {
          senderId: 'user_b',
          text: 'Bob message',
          createdAt: Timestamp.now(),
          seen: false,
          reactions: {},
        });
      });

      const dbA = getDb('user_a');

      // Valid preview update linking to msg_from_a -> ALLOWED
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Real message',
          lastMessageId: 'msg_from_a',
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          deletedBy: [],
          isTyping_user_a: false,
          unreadCount_user_b: 1,
        })
      );

      // Fake lastMessageId non-existent in messages -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Spoofed message',
          lastMessageId: 'non_existent_msg_id',
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          unreadCount_user_b: 2,
        })
      );

      // lastMessageId authored by user_b -> DENIED for user_a
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Bob message',
          lastMessageId: 'msg_from_b',
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          unreadCount_user_b: 2,
        })
      );

      // Attempting to inflate unreadCount_user_b by more than +1 (e.g. from 1 to 5) -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Real message',
          lastMessageId: 'msg_from_a',
          lastTimestamp: serverTimestamp(),
          unreadBy: ['user_b'],
          unreadCount_user_b: 5,
        })
      );
    });
  });

  describe('4. Blocking & Media/Voice Consent Enforcement on Send', () => {
    const chatId = 'chat_consent_test';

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
          lastMessage: null,
          lastTimestamp: Timestamp.now(),
        });
      });
    });

    it('Direct media send without recipient consent is DENIED; succeeds when consent is granted', async () => {
      const dbA = getDb('user_a');

      // Attempting to send photo before B granted allowMedia_user_a -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_photo_1'), {
          senderId: 'user_a',
          text: '',
          mediaUrl: 'data:image/jpeg;base64,samplephoto',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );

      // B grants media consent to A
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'chats', chatId), {
          allowMedia_user_a: true,
        });
      });

      // Now A sending photo -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_photo_1'), {
          senderId: 'user_a',
          text: '',
          mediaUrl: 'data:image/jpeg;base64,samplephoto',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });

    it('Direct voice send without recipient consent is DENIED; succeeds when consent is granted', async () => {
      const dbA = getDb('user_a');

      // Attempting to send voice note before B granted allowVoice_user_a -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_voice_1'), {
          senderId: 'user_a',
          text: '',
          audioUrl: 'data:audio/m4a;base64,samplevoice',
          audioDuration: 5,
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );

      // B grants voice consent to A
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'chats', chatId), {
          allowVoice_user_a: true,
        });
      });

      // Now A sending voice note -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_voice_1'), {
          senderId: 'user_a',
          text: '',
          audioUrl: 'data:audio/m4a;base64,samplevoice',
          audioDuration: 5,
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });

    it('Sending message when chat is blocked in chat.blockedBy is DENIED', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'chats', chatId), {
          blockedBy: ['user_b'],
        });
      });

      const dbA = getDb('user_a');

      // A cannot send message to blocked chat -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_blocked_chat'), {
          senderId: 'user_a',
          text: 'Trying to speak',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });

    it('Sending message when sender or recipient has blocked the other in profile is DENIED', async () => {
      // User B blocked user A in profile
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'users', 'user_b'), {
          blockedUids: ['user_a'],
        });
      });

      const dbA = getDb('user_a');

      // A cannot send message because B blocked A -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', chatId, 'messages', 'msg_blocked_profile'), {
          senderId: 'user_a',
          text: 'Hello B?',
          createdAt: serverTimestamp(),
          seen: false,
          reactions: {},
        })
      );
    });

    it('Creating chat when either user has blocked the other or pre-granting permissions is DENIED', async () => {
      // User A blocked user C
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await updateDoc(doc(adminDb, 'users', 'user_a'), {
          blockedUids: ['user_c'],
        });
      });

      const dbA = getDb('user_a');

      // A attempting to create chat with blocked user C -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', 'chat_ac'), {
          participants: ['user_a', 'user_c'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
        })
      );

      // A attempting to pre-grant permissions on chat creation -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'chats', 'chat_pregrant'), {
          participants: ['user_a', 'user_b'],
          creatorId: 'user_a',
          source: 'random',
          deletedBy: [],
          blockedBy: [],
          allowMedia_user_a: true,
        })
      );
    });
  });

  describe('5. Reactions and Read Receipts', () => {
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

  describe('6. User Profiles, Quotas, Moderation & Privacy', () => {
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

      await assertFails(
        setDoc(doc(dbA, 'users', 'user_a'), {
          uid: 'user_a',
          displayName: 'Alice',
          streakDays: 10,
        })
      );

      // Clean profile creation -> ALLOWED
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

      // Owner B forging quotaBonus -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          quotaBonus: 10,
        })
      );

      // Owner B resetting quotaUsed -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          quotaUsed: 0,
        })
      );

      // Owner B forging quotaDate -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          quotaDate: '2026-11-25',
        })
      );

      // Owner B incrementing streakDays -> DENIED
      await assertFails(
        updateDoc(doc(dbB, 'users', 'user_b'), {
          streakDays: 20,
        })
      );

      // Owner B updating legitimate profile fields (displayName, status) -> ALLOWED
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

      // User A writing private account doc (e.g. email) -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'users', 'user_a', 'private', 'account'), {
          email: 'alice@example.com',
          createdAt: serverTimestamp(),
        })
      );

      // User A reading own private doc -> ALLOWED
      await assertSucceeds(getDoc(doc(dbA, 'users', 'user_a', 'private', 'account')));

      // User B attempting to read user A's private doc -> DENIED
      await assertFails(getDoc(doc(dbB, 'users', 'user_a', 'private', 'account')));

      // User B attempting to write to user A's private doc -> DENIED
      await assertFails(
        setDoc(doc(dbB, 'users', 'user_a', 'private', 'account'), {
          email: 'hacked@example.com',
        })
      );
    });
  });

  describe('7. Reports Deduplication & Safe Lifecycle', () => {
    beforeEach(async () => {
      await seedUsers();
    });

    it('Enforces 1 report per reporterUid_reportedUid pair with exact document ID format', async () => {
      const dbA = getDb('user_a');

      // Valid report against B with docId user_a_user_b -> ALLOWED
      await assertSucceeds(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          details: 'Inappropriate language',
          createdAt: serverTimestamp(),
        })
      );

      // Report with arbitrary docId (e.g. random_uuid) -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'reports', 'arbitrary_report_id_123'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          details: 'Inappropriate language',
          createdAt: serverTimestamp(),
        })
      );
    });

    it('Requires target user existence and denies reporting oneself', async () => {
      const dbA = getDb('user_a');

      // Target user does NOT exist in users collection -> DENIED
      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_nonexistent_user'), {
          reporterUid: 'user_a',
          reportedUid: 'nonexistent_user',
          reason: 'Spam',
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
    });

    it('Denies duplicate submission, reading, editing, or deleting reports', async () => {
      const dbA = getDb('user_a');

      // Submit first report
      await assertSucceeds(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Harassment',
          createdAt: serverTimestamp(),
        })
      );

      // Duplicate submission (overwriting existing report) -> DENIED (update is false)
      await assertFails(
        setDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reporterUid: 'user_a',
          reportedUid: 'user_b',
          reason: 'Second report attempt',
          createdAt: serverTimestamp(),
        })
      );

      // Updating submitted report -> DENIED
      await assertFails(
        updateDoc(doc(dbA, 'reports', 'user_a_user_b'), {
          reason: 'Changed reason',
        })
      );

      // Reading reports -> DENIED
      await assertFails(getDoc(doc(dbA, 'reports', 'user_a_user_b')));

      // Deleting reports -> DENIED
      await assertFails(deleteDoc(doc(dbA, 'reports', 'user_a_user_b')));
    });
  });

  describe('8. Legitimate End-to-End Chat Workflow', () => {
    beforeEach(async () => {
      await seedUsers();
    });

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

      // Update chat metadata on send with valid lastMessageId
      await assertSucceeds(
        updateDoc(doc(dbA, 'chats', chatId), {
          lastMessage: 'Hello Bob!',
          lastMessageId: 'msg_send_1',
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
