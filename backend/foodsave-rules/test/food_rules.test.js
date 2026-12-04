import { readFileSync } from 'node:fs';
import { before, beforeEach, after, test } from 'node:test';

import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';

import {
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
  deleteDoc,
  Timestamp,
} from 'firebase/firestore';

let env;

const now = Timestamp.fromDate(new Date('2026-12-03T00:00:00Z'));

const sampleFood = {
  name: 'Táo',
  category: 'Trái cây',
  quantity: 2,
  unit: 'quả',
  expiryDate: '2026-12-10T00:00:00.000',
  storageLocation: 'fridge',
  createdAt: now,
  updatedAt: now,
};

function foodDb(uid) {
  return env.authenticatedContext(uid).firestore();
}

function foodRef(db, familyId = 'family-A', foodId = 'food-1') {
  return doc(db, 'families', familyId, 'foods', foodId);
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-foodsave-rules',
    firestore: {
      host: '127.0.0.1',
      port: 8182,
      rules: readFileSync(
        new URL('../firestore.rules', import.meta.url),
        'utf8'
      ),
    },
  });
});

beforeEach(async () => {
  await env.clearFirestore();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'families', 'family-A'), {
      memberIds: ['user-A', 'user-A2'],
    });

    await setDoc(doc(db, 'families', 'family-B'), {
      memberIds: ['user-B'],
    });

    await setDoc(foodRef(db), sampleFood);
  });
});

after(async () => {
  if (env) await env.cleanup();
});

test('Thành viên gia đình A đọc được thực phẩm', async () => {
  await assertSucceeds(getDoc(foodRef(foodDb('user-A'))));
});

test('Thành viên thứ hai đọc được danh sách gia đình A', async () => {
  await assertSucceeds(
    getDocs(collection(foodDb('user-A2'), 'families', 'family-A', 'foods'))
  );
});

test('Gia đình B không đọc được thực phẩm gia đình A', async () => {
  await assertFails(getDoc(foodRef(foodDb('user-B'))));
});

test('Khách chưa đăng nhập bị từ chối', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(foodRef(db)));
});

test('Thành viên được thêm thực phẩm hợp lệ', async () => {
  await assertSucceeds(
    setDoc(foodRef(foodDb('user-A'), 'family-A', 'food-2'), sampleFood)
  );
});

test('Người ngoài không được thêm thực phẩm', async () => {
  await assertFails(
    setDoc(foodRef(foodDb('user-B'), 'family-A', 'food-2'), sampleFood)
  );
});

test('Số lượng âm bị từ chối', async () => {
  await assertFails(
    setDoc(foodRef(foodDb('user-A'), 'family-A', 'bad-food'), {
      ...sampleFood,
      quantity: -5,
    })
  );
});

test('Thành viên được sửa số lượng', async () => {
  await assertSucceeds(
    updateDoc(foodRef(foodDb('user-A')), {
      quantity: 3,
      updatedAt: now,
    })
  );
});

test('Không được thay đổi thời điểm tạo thực phẩm', async () => {
  await assertFails(
    updateDoc(foodRef(foodDb('user-A')), {
      createdAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00Z')),
    })
  );
});

test('Người ngoài không được xóa thực phẩm', async () => {
  await assertFails(
    deleteDoc(foodRef(foodDb('user-B')))
  );
});

test('Thành viên được lưu lịch sử kiểm tra', async () => {
  const db = foodDb('user-A');

  await assertSucceeds(
    setDoc(
      doc(db, 'families/family-A/foods/food-1/checks/check-1'),
      {
        foodId: 'food-1',
        checkedAt: '2026-12-03T10:00:00.000',
        resultSummary: 'Bề mặt có thay đổi.',
        visibleChanges: ['Vùng màu sẫm'],
        createdAt: now,
      }
    )
  );
});

test('Gia đình B không được đọc lịch sử gia đình A', async () => {
  await assertFails(
    getDocs(
      collection(
        foodDb('user-B'),
        'families/family-A/foods/food-1/checks'
      )
    )
  );
});
