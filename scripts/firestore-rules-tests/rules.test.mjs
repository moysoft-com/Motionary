import { readFile } from 'node:fs/promises';
import { test, after } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, deleteDoc, updateDoc, writeBatch, serverTimestamp } from 'firebase/firestore';

const rules = await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8');
const env = await initializeTestEnvironment({ projectId: 'demo-motionary-rules', firestore: { rules } });
after(() => env.cleanup());

const post = (owner = 'owner', votes = 1, extra = {}) => ({
  title: 'A valid idea', description: 'A valid description for this idea',
  normalizedTitle: 'a valid idea', normalizationKey: 'a'.repeat(64),
  ownerID: owner, votes, status: 'approved', createdAt: new Date(), updatedAt: new Date(), ...extra,
});
const user = uid => env.authenticatedContext(uid).firestore();
const vote = uid => ({ userID: uid, createdAt: serverTimestamp() });
async function seed(path, data) {
  await env.withSecurityRulesDisabled(ctx => setDoc(doc(ctx.firestore(), path), data));
}
async function reset() { await env.clearFirestore(); }

test('create, vote, unvote and delete a suggestion', async () => {
  await reset();
  const db = user('owner');
  const batch = writeBatch(db);
  batch.set(doc(db, 'suggestions/p'), { ...post(), createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
  batch.set(doc(db, 'suggestions/p/votes/owner'), vote('owner'));
  batch.set(doc(db, 'suggestionCooldowns/owner'), { ownerID: 'owner', lastSubmittedAt: serverTimestamp() });
  batch.set(doc(db, `suggestionKeys/${'a'.repeat(64)}`), { suggestionID: 'p', ownerID: 'owner', createdAt: serverTimestamp() });
  await assertSucceeds(batch.commit());
  const other = user('other');
  const add = writeBatch(other);
  add.set(doc(other, 'suggestions/p/votes/other'), vote('other'));
  add.update(doc(other, 'suggestions/p'), { votes: 2, updatedAt: serverTimestamp() });
  await assertSucceeds(add.commit());
  const remove = writeBatch(other);
  remove.delete(doc(other, 'suggestions/p/votes/other'));
  remove.update(doc(other, 'suggestions/p'), { votes: 1, updatedAt: serverTimestamp() });
  await assertSucceeds(remove.commit());
  const del = writeBatch(db);
  del.delete(doc(db, 'suggestions/p/votes/owner'));
  del.delete(doc(db, 'suggestions/p'));
  await assertSucceeds(del.commit());
});

test('owner can edit and delete a suggestion with other users votes', async () => {
  await reset();
  await seed('suggestions/p', post('owner', 2));
  await seed('suggestions/p/votes/owner', { userID: 'owner', createdAt: new Date() });
  await seed('suggestions/p/votes/other', { userID: 'other', createdAt: new Date() });
  const db = user('owner');
  await assertSucceeds(updateDoc(doc(db, 'suggestions/p'), { title: 'Updated idea', updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(db, 'suggestions/p/votes/other')));
  const del = writeBatch(db);
  del.delete(doc(db, 'suggestions/p/votes/owner'));
  del.delete(doc(db, 'suggestions/p/votes/other'));
  del.delete(doc(db, 'suggestions/p'));
  await assertSucceeds(del.commit());
});

test('reporting remains available and another user cannot edit a post', async () => {
  await reset();
  await seed('suggestions/p', post());
  const db = user('other');
  await assertFails(updateDoc(doc(db, 'suggestions/p'), { title: 'Modified by someone else', updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(db, 'suggestionReports/p_other'), {
    suggestionID: 'p', reporterID: 'other', reason: 'spam', details: '',
    status: 'pending', createdAt: serverTimestamp(),
  }));
});

test('reject counter changes without a new or removed vote', async () => {
  await reset();
  await seed('suggestions/p', post());
  await seed('suggestions/p/votes/owner', { userID: 'owner', createdAt: new Date() });
  const owner = user('owner');
  await assertFails(updateDoc(doc(owner, 'suggestions/p'), { votes: 2, updatedAt: serverTimestamp() }));
  const other = user('other');
  await assertFails(updateDoc(doc(other, 'suggestions/p'), { votes: 0, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(other, 'suggestions/p/votes/other'), vote('other')));
  await assertFails(deleteDoc(doc(owner, 'suggestions/p/votes/owner')));
});

test('cooldown cannot be deleted or reset by its owner', async () => {
  await reset();
  await seed('suggestionCooldowns/owner', { ownerID: 'owner', lastSubmittedAt: new Date() });
  const db = user('owner');
  await assertFails(deleteDoc(doc(db, 'suggestionCooldowns/owner')));
  await assertFails(setDoc(doc(db, 'suggestionCooldowns/owner'), { ownerID: 'owner', lastSubmittedAt: serverTimestamp() }));
  const second = writeBatch(db);
  second.set(doc(db, 'suggestions/second'), { ...post(), createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
  second.set(doc(db, 'suggestions/second/votes/owner'), vote('owner'));
  second.set(doc(db, 'suggestionCooldowns/owner'), { ownerID: 'owner', lastSubmittedAt: serverTimestamp() });
  await assertFails(second.commit());
});

test('legacy vote can be removed once', async () => {
  await reset();
  await seed('suggestions/p', post('owner', 2, { votedUsers: ['owner', 'other'] }));
  const db = user('other');
  const duplicate = writeBatch(db);
  duplicate.set(doc(db, 'suggestions/p/votes/other'), vote('other'));
  duplicate.update(doc(db, 'suggestions/p'), { votes: 3, updatedAt: serverTimestamp() });
  await assertFails(duplicate.commit());
  await assertSucceeds(updateDoc(doc(db, 'suggestions/p'), { votes: 1, votedUsers: ['owner'], updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db, 'suggestions/p'), { votes: 0, votedUsers: ['owner'], updatedAt: serverTimestamp() }));
});
