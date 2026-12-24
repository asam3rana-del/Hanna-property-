import { readFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const projectId = 'demo-hanna-property';
let env;

before(async () => {
  const rules = await readFile(new URL('../firestore.rules', import.meta.url), 'utf8');
  env = await initializeTestEnvironment({ projectId, firestore: { rules } });
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'gym_members/owner-device'), { gym: 'PRP-A', owner: true, access: 'admin' });
    await setDoc(doc(db, 'gym_members/manager-device'), { gym: 'PRP-A', access: 'manager' });
    await setDoc(doc(db, 'gym_members/reception-device'), { gym: 'PRP-A', access: 'reception' });
    await setDoc(doc(db, 'gyms/PRP-A/properties/property-1'), { id: 'property-1', name: 'Sample House', deleted: 0 });
    await setDoc(doc(db, 'gyms/PRP-A/expenses/expense-1'), { id: 'expense-1', amount: 500, deleted: 0 });
    await setDoc(doc(db, 'gyms/PRP-A/payments/pay-1'), { id: 'pay-1', amount: 1500, side: 'comm_buyer', deleted: 0 });
  });
});

after(async () => {
  if (env) await env.cleanup();
});

test('unapproved and unauthenticated devices cannot read agency data', async () => {
  const unauth = env.unauthenticatedContext().firestore();
  const unapproved = env.authenticatedContext('unknown-device').firestore();
  await assertFails(getDoc(doc(unauth, 'gyms/PRP-A/properties/property-1')));
  await assertFails(getDoc(doc(unapproved, 'gyms/PRP-A/properties/property-1')));
});

test('reception can read properties but not expenses', async () => {
  const db = env.authenticatedContext('reception-device').firestore();
  await assertSucceeds(getDoc(doc(db, 'gyms/PRP-A/properties/property-1')));
  await assertFails(getDoc(doc(db, 'gyms/PRP-A/expenses/expense-1')));
});

test('staff may add properties, clients and requirements, but not deals, money or settings', async () => {
  const db = env.authenticatedContext('reception-device').firestore();
  for (const t of ['clients', 'properties', 'property_photos', 'requirements', 'match_log']) {
    await assertSucceeds(setDoc(doc(db, `gyms/PRP-A/${t}/new-1`), { id: 'new-1', deleted: 0 }));
    await assertSucceeds(updateDoc(doc(db, `gyms/PRP-A/${t}/new-1`), { notes: 'x' }));
    await assertFails(updateDoc(doc(db, `gyms/PRP-A/${t}/new-1`), { deleted: 1 }));
  }
  for (const t of ['deals', 'payments', 'expenses']) {
    await assertFails(setDoc(doc(db, `gyms/PRP-A/${t}/new-1`), { id: 'new-1', deleted: 0 }));
    await assertFails(getDoc(doc(db, `gyms/PRP-A/${t}/new-1`)));
  }
  await assertFails(setDoc(doc(db, 'gyms/PRP-A/settings/gym_name'), { value: 'Changed' }));
});

test('reception cannot edit or delete a payment', async () => {
  const db = env.authenticatedContext('reception-device').firestore();
  await assertFails(updateDoc(doc(db, 'gyms/PRP-A/payments/pay-1'), { amount: 1 }));
  await assertFails(deleteDoc(doc(db, 'gyms/PRP-A/payments/pay-1')));
});

test('manager cannot modify user accounts or settings', async () => {
  const db = env.authenticatedContext('manager-device').firestore();
  await assertFails(setDoc(doc(db, 'gyms/PRP-A/users/user-2'), { id: 'user-2', username: 'new-user' }));
  await assertFails(setDoc(doc(db, 'gyms/PRP-A/settings/gym_name'), { value: 'Changed' }));
  await assertSucceeds(setDoc(doc(db, 'gyms/PRP-A/deals/deal-1'), { id: 'deal-1', price: 5000000 }));
});

test('owner can manage settings', async () => {
  const db = env.authenticatedContext('owner-device').firestore();
  await assertSucceeds(setDoc(doc(db, 'gyms/PRP-A/settings/gym_name'), { value: 'Hanna Property' }));
});

test('reception defaults safely when access field is missing', async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'gym_members/legacy-device'), { gym: 'PRP-A' });
  });
  const db = env.authenticatedContext('legacy-device').firestore();
  await assertSucceeds(getDoc(doc(db, 'gyms/PRP-A/properties/property-1')));
  await assertFails(getDoc(doc(db, 'gyms/PRP-A/expenses/expense-1')));
});
