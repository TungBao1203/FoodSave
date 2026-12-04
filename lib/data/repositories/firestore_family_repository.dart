import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/family_member_model.dart';
import '../models/food_model.dart';
import 'family_repository.dart';
import 'firestore_payment_service.dart';

/// Repository kết nối trực tiếp Cloud Firestore (`foodsave-58919`) cho Màn hình 09 & 10.
///
/// Schema thống nhất với nhóm:
/// - `users/{uid}`: thông tin cá nhân, `familyId` đang hoạt động, `isPremium`
/// - `families/{familyId}`: tên nhóm, `inviteCode` 6 ký tự, `ownerId`, `isPremium`, `maxMembers`, `memberIds`
/// - `families/{familyId}/members/{uid}`: danh sách thành viên trong nhóm
/// - `invitations/{inviteId}`: lời mời tham gia nhóm qua Gmail
///
/// Khi người dùng đang ở chế độ Demo (chưa đăng nhập FirebaseAuth), tự động fallback
/// về [FamilyRepository] (in-memory) để trải nghiệm demo vẫn mượt mà không lỗi.
class FirestoreFamilyRepository implements IFamilyRepository {
  static final FirestoreFamilyRepository _instance =
      FirestoreFamilyRepository._internal();
  factory FirestoreFamilyRepository() => _instance;
  FirestoreFamilyRepository._internal();

  final FamilyRepository _fallback = FamilyRepository();

  User? get _currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _usersCol =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _familiesCol =>
      _db.collection('families');
  CollectionReference<Map<String, dynamic>> get _invitationsCol =>
      _db.collection('invitations');

  static const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _avatarPalette = [
    0xFFD6ECD9,
    0xFFFDE8E0,
    0xFFE3F2FD,
    0xFFFFF3E0,
    0xFFF3E5F5,
  ];

  String _generateInviteCode() {
    final rng = Random.secure();
    return List.generate(6, (_) => _codeChars[rng.nextInt(_codeChars.length)])
        .join();
  }

  String _resolveDisplayName(User user) {
    final dn = user.displayName?.trim() ?? '';
    if (dn.isNotEmpty) return dn;
    final email = user.email?.trim() ?? '';
    if (email.contains('@')) {
      final raw = email.split('@').first;
      if (raw.isNotEmpty) {
        return raw[0].toUpperCase() + raw.substring(1);
      }
    }
    if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty) {
      return user.phoneNumber!;
    }
    return 'Thành viên';
  }

  String _initialOf(String name) {
    final t = name.trim();
    return t.isNotEmpty ? t[0].toUpperCase() : 'U';
  }

  int _pickColorForUid(String uid) {
    return _avatarPalette[uid.hashCode.abs() % _avatarPalette.length];
  }

  bool _isUserDataPremium(Map<String, dynamic>? userData) {
    if (userData == null) return false;
    final flag = (userData['isPremium'] as bool?) ?? false;
    if (!flag) return false;
    final expiryTs = userData['premiumExpiryDate'];
    if (expiryTs is Timestamp && expiryTs.toDate().isBefore(DateTime.now())) {
      return false;
    }
    return true;
  }

  /// Đảm bảo user có hồ sơ trong `users/{uid}` và ít nhất 1 nhóm gia đình trên Firestore.
  Future<String> _ensureActiveFamilyId(User user) async {
    final userRef = _usersCol.doc(user.uid);
    final userSnap = await userRef.get();
    final displayName = _resolveDisplayName(user);
    final email = user.email?.trim().toLowerCase() ?? '';

    String? familyId = userSnap.data()?['familyId'] as String?;
    final bool userIsPremium = _isUserDataPremium(userSnap.data());

    // Kiểm tra nhóm đang chọn có còn tồn tại và user vẫn là thành viên hay không
    if (familyId != null && familyId.isNotEmpty) {
      final famSnap = await _familiesCol.doc(familyId).get();
      if (famSnap.exists) {
        final memberIds = List<String>.from(famSnap.data()?['memberIds'] ?? []);
        if (memberIds.contains(user.uid)) {
          // Đồng bộ lại thông tin email/tên user nếu cần (không ghi đè isPremium đã có)
          if (!userSnap.exists) {
            await userRef.set({
              'uid': user.uid,
              'displayName': displayName,
              'email': email,
              'familyId': familyId,
              'isPremium': userIsPremium,
              'avatarColor': _pickColorForUid(user.uid),
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          }
          return familyId;
        }
      }
      familyId = null;
    }

    // Tìm xem user có đang ở trong bất kỳ nhóm nào khác không (vd: vừa được mời qua Gmail)
    final existingGroups = await _familiesCol
        .where('memberIds', arrayContains: user.uid)
        .limit(1)
        .get();

    if (existingGroups.docs.isNotEmpty) {
      final foundId = existingGroups.docs.first.id;
      final updatePayload = <String, dynamic>{
        'uid': user.uid,
        'displayName': displayName,
        'email': email,
        'familyId': foundId,
        'avatarColor': _pickColorForUid(user.uid),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!userSnap.exists) {
        updatePayload['isPremium'] = false;
      }
      await userRef.set(updatePayload, SetOptions(merge: true));
      return foundId;
    }

    // Chưa có nhóm nào -> tạo nhóm mặc định "Nhà mình" với mã mời 6 ký tự thật
    final newFamilyRef = _familiesCol.doc();
    final inviteCode = _generateInviteCode();
    final colorValue = _pickColorForUid(user.uid);

    await newFamilyRef.set({
      'name': 'Nhà mình',
      'inviteCode': inviteCode,
      'ownerId': user.uid,
      'isPremium': userIsPremium,
      'maxMembers': userIsPremium ? 999 : 2,
      'memberIds': [user.uid],
      'createdAt': FieldValue.serverTimestamp(),
    });

    await newFamilyRef.collection('members').doc(user.uid).set({
      'userId': user.uid,
      'name': displayName,
      'email': email,
      'role': 'Chủ hộ',
      'isOwner': true,
      'avatarColor': colorValue,
      'joinedAt': FieldValue.serverTimestamp(),
    });

    final userPayload = <String, dynamic>{
      'uid': user.uid,
      'displayName': displayName,
      'email': email,
      'familyId': newFamilyRef.id,
      'avatarColor': colorValue,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (!userSnap.exists) {
      userPayload['isPremium'] = false;
      userPayload['createdAt'] = FieldValue.serverTimestamp();
    }
    await userRef.set(userPayload, SetOptions(merge: true));

    return newFamilyRef.id;
  }

  Future<FamilyGroupModel> _loadGroupFromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
    String currentUid, {
    bool userIsPremium = false,
  }) async {
    final data = doc.data() ?? {};
    final ownerId = (data['ownerId'] as String?) ?? '';
    final membersSnap = await doc.reference
        .collection('members')
        .orderBy('joinedAt', descending: false)
        .get();

    // Đọc thông tin Premium cá nhân & suất được cấp của từng thành viên (song song)
    final memberUids = membersSnap.docs
        .map((mDoc) => (mDoc.data()['userId'] as String?) ?? mDoc.id)
        .toList();
    final userDocs = await Future.wait(
      memberUids.map((uid) => _usersCol.doc(uid).get()),
    );
    final userMap = <String, Map<String, dynamic>>{};
    for (int i = 0; i < memberUids.length; i++) {
      final d = userDocs[i].data();
      if (d != null) {
        userMap[memberUids[i]] = d;
      }
    }

    final members = membersSnap.docs.map((mDoc) {
      final m = mDoc.data();
      final uid = (m['userId'] as String?) ?? mDoc.id;
      final name = (m['name'] as String?)?.trim();
      final displayName = (name != null && name.isNotEmpty) ? name : 'Thành viên';
      final isOwner = (m['isOwner'] as bool?) ?? (uid == ownerId);
      final colorInt = (m['avatarColor'] as int?) ?? _pickColorForUid(uid);
      final joinedTs = m['joinedAt'];
      final joinedDate =
          joinedTs is Timestamp ? joinedTs.toDate() : DateTime.now();

      final uData = userMap[uid];
      final hasOwnPremium = _isUserDataPremium(uData);
      final rawGranterUid = uData?['grantedPremiumByUid'] as String?;
      final grantedExpiry = uData?['grantedPremiumExpiryDate'];
      final grantedValid = rawGranterUid != null &&
          rawGranterUid.isNotEmpty &&
          !(grantedExpiry is Timestamp &&
              grantedExpiry.toDate().isBefore(DateTime.now()));

      return FamilyMemberModel(
        id: uid,
        name: displayName,
        email: (m['email'] as String?) ?? '',
        role: isOwner ? 'Chủ hộ' : ((m['role'] as String?) ?? 'Thành viên'),
        avatarLetter: _initialOf(displayName),
        avatarBgColor: Color(colorInt),
        isOwner: isOwner,
        isCurrentUser: uid == currentUid,
        hasOwnPremium: hasOwnPremium,
        grantedPremiumByUid: grantedValid ? rawGranterUid : null,
        joinedDate: joinedDate,
      );
    }).toList();

    // Chủ hộ luôn đứng đầu danh sách
    members.sort((a, b) {
      if (a.isOwner && !b.isOwner) return -1;
      if (!a.isOwner && b.isOwner) return 1;
      return a.joinedDate.compareTo(b.joinedDate);
    });

    return FamilyGroupModel(
      id: doc.id,
      name: (data['name'] as String?) ?? 'Nhà mình',
      iconKey: (data['iconKey'] as String?) ?? FamilyGroupIcons.defaultKey,
      inviteCode: (data['inviteCode'] as String?) ?? 'U4RGDP',
      ownerId: ownerId,
      maxMembers: 999,
      isPremium: userIsPremium,
      points: (data['points'] as num?)?.toInt() ?? 0,
      totalCookedCount: (data['totalCookedCount'] as num?)?.toInt() ?? 0,
      totalRescuedIngredients:
          (data['totalRescuedIngredients'] as num?)?.toInt() ?? 0,
      members: members,
    );
  }

  Future<bool> _fetchUserIsPremium(String uid) async {
    return FirestorePaymentService().isUserEffectivelyPremium(uid);
  }

  @override
  Future<FamilyGroupModel> getFamilyGroup() async {
    final user = _currentUser;
    if (user == null) return _fallback.getFamilyGroup();

    final activeId = await _ensureActiveFamilyId(user);
    final results = await Future.wait([
      _familiesCol.doc(activeId).get(),
      _fetchUserIsPremium(user.uid),
    ]);
    final doc = results[0] as DocumentSnapshot<Map<String, dynamic>>;
    final userIsPremium = results[1] as bool;
    return _loadGroupFromDoc(doc, user.uid, userIsPremium: userIsPremium);
  }

  @override
  Future<List<FamilyGroupModel>> getUserFamilyGroups() async {
    final user = _currentUser;
    if (user == null) return _fallback.getUserFamilyGroups();

    await _ensureActiveFamilyId(user);
    final results = await Future.wait([
      _familiesCol.where('memberIds', arrayContains: user.uid).get(),
      _fetchUserIsPremium(user.uid),
    ]);
    final snap = results[0] as QuerySnapshot<Map<String, dynamic>>;
    final userIsPremium = results[1] as bool;

    final groups = <FamilyGroupModel>[];
    for (final doc in snap.docs) {
      groups.add(
        await _loadGroupFromDoc(doc, user.uid, userIsPremium: userIsPremium),
      );
    }
    return groups;
  }

  @override
  Future<void> selectActiveGroup(String groupId) async {
    final user = _currentUser;
    if (user == null) return _fallback.selectActiveGroup(groupId);

    await _usersCol.doc(user.uid).set({
      'familyId': groupId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<FamilyGroupModel> createGroup(
    String name, {
    String iconKey = FamilyGroupIcons.defaultKey,
  }) async {
    final user = _currentUser;
    if (user == null) return _fallback.createGroup(name, iconKey: iconKey);

    final trimmed = name.trim().isNotEmpty ? name.trim() : 'Nhóm gia đình mới';
    final displayName = _resolveDisplayName(user);
    final email = user.email?.trim().toLowerCase() ?? '';
    final userSnap = await _usersCol.doc(user.uid).get();
    final isPremium = _isUserDataPremium(userSnap.data());
    final colorValue = _pickColorForUid(user.uid);

    final newRef = _familiesCol.doc();
    await newRef.set({
      'name': trimmed,
      'iconKey': iconKey,
      'inviteCode': _generateInviteCode(),
      'ownerId': user.uid,
      'isPremium': isPremium,
      'maxMembers': isPremium ? 999 : 2,
      'memberIds': [user.uid],
      'createdAt': FieldValue.serverTimestamp(),
    });

    await newRef.collection('members').doc(user.uid).set({
      'userId': user.uid,
      'name': displayName,
      'email': email,
      'role': 'Chủ hộ',
      'isOwner': true,
      'avatarColor': colorValue,
      'joinedAt': FieldValue.serverTimestamp(),
    });

    await _usersCol.doc(user.uid).set({
      'familyId': newRef.id,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final doc = await newRef.get();
    return _loadGroupFromDoc(doc, user.uid);
  }

  @override
  Future<FamilyGroupModel> joinGroupByCode(String inviteCode) async {
    final user = _currentUser;
    if (user == null) return _fallback.joinGroupByCode(inviteCode);

    final normalized = inviteCode.trim().toUpperCase();
    if (normalized.length != 6) {
      throw Exception('Mã mời phải gồm đúng 6 ký tự.');
    }

    final querySnap = await _familiesCol
        .where('inviteCode', isEqualTo: normalized)
        .limit(1)
        .get();

    if (querySnap.docs.isEmpty) {
      throw Exception('Không tìm thấy nhóm với mã "$normalized".');
    }

    final targetDoc = querySnap.docs.first;
    final data = targetDoc.data();
    final memberIds = List<String>.from(data['memberIds'] ?? []);

    if (!memberIds.contains(user.uid)) {
      final displayName = _resolveDisplayName(user);
      final email = user.email?.trim().toLowerCase() ?? '';
      final colorValue = _pickColorForUid(user.uid);

      await targetDoc.reference.update({
        'memberIds': FieldValue.arrayUnion([user.uid]),
      });

      await targetDoc.reference.collection('members').doc(user.uid).set({
        'userId': user.uid,
        'name': displayName,
        'email': email,
        'role': 'Thành viên',
        'isOwner': false,
        'avatarColor': colorValue,
        'joinedAt': FieldValue.serverTimestamp(),
      });
    }

    await _usersCol.doc(user.uid).set({
      'familyId': targetDoc.id,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final updatedDoc = await targetDoc.reference.get();
    final userIsPremium = await _fetchUserIsPremium(user.uid);
    return _loadGroupFromDoc(updatedDoc, user.uid, userIsPremium: userIsPremium);
  }

  @override
  Future<bool> removeMember(String memberId) async {
    final user = _currentUser;
    if (user == null) return _fallback.removeMember(memberId);

    final activeId = await _ensureActiveFamilyId(user);
    final familyRef = _familiesCol.doc(activeId);

    await familyRef.collection('members').doc(memberId).delete();
    await familyRef.update({
      'memberIds': FieldValue.arrayRemove([memberId]),
    });

    // Tự động thu hồi suất Premium Gia đình nếu thành viên bị xóa đang giữ suất tại nhóm này
    await FirestorePaymentService().cleanupSeatsOnMemberLeave(
      memberUid: memberId,
      familyId: activeId,
    );

    return true;
  }

  @override
  Future<bool> deleteGroup() async {
    final user = _currentUser;
    if (user == null) return _fallback.deleteGroup();

    final activeId = await _ensureActiveFamilyId(user);
    final familyRef = _familiesCol.doc(activeId);
    final famSnap = await familyRef.get();
    final memberIds = List<String>.from(famSnap.data()?['memberIds'] ?? []);

    // Thu hồi toàn bộ suất Premium Gia đình gắn với nhóm sắp xóa
    await FirestorePaymentService().cleanupSeatsOnGroupDelete(
      familyId: activeId,
      memberIds: memberIds,
    );

    // Xóa toàn bộ sub-collection members trước khi xóa document nhóm
    final membersSnap = await familyRef.collection('members').get();
    final batch = _db.batch();
    for (final m in membersSnap.docs) {
      batch.delete(m.reference);
    }
    batch.delete(familyRef);
    await batch.commit();

    // Gỡ liên kết familyId hiện tại của user
    await _usersCol.doc(user.uid).set({
      'familyId': null,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return true;
  }

  @override
  Future<bool> leaveGroup({String? groupId, String? newOwnerUid}) async {
    final user = _currentUser;
    if (user == null) {
      return _fallback.leaveGroup(groupId: groupId, newOwnerUid: newOwnerUid);
    }

    final targetId = groupId ?? await _ensureActiveFamilyId(user);
    final familyRef = _familiesCol.doc(targetId);
    final famSnap = await familyRef.get();
    if (!famSnap.exists) return false;

    final ownerId = (famSnap.data()?['ownerId'] as String?) ?? '';

    // Tự động thu hồi suất Premium nếu người rời là người nhận suất hoặc người cấp suất tại nhóm này
    await FirestorePaymentService().cleanupSeatsOnMemberLeave(
      memberUid: user.uid,
      familyId: targetId,
    );

    // Rút tài khoản hiện tại khỏi nhóm
    await familyRef.collection('members').doc(user.uid).delete();
    await familyRef.update({
      'memberIds': FieldValue.arrayRemove([user.uid]),
    });

    // Kiểm tra các thành viên còn lại
    final remainingMembers = await familyRef
        .collection('members')
        .orderBy('joinedAt', descending: false)
        .get();

    if (remainingMembers.docs.isEmpty) {
      // Không còn ai trong nhóm thì dọn nhóm trống
      await familyRef.delete();
    } else if (ownerId == user.uid) {
      // Chủ hộ rời nhóm nhưng nhóm vẫn còn người thân -> chuyển quyền Chủ hộ
      // Ưu tiên người được chỉ định [newOwnerUid], nếu không có thì chọn người vào sớm nhất
      QueryDocumentSnapshot<Map<String, dynamic>> nextOwnerDoc =
          remainingMembers.docs.first;
      if (newOwnerUid != null && newOwnerUid.isNotEmpty) {
        for (final doc in remainingMembers.docs) {
          final docUid = (doc.data()['userId'] as String?) ?? doc.id;
          if (docUid == newOwnerUid) {
            nextOwnerDoc = doc;
            break;
          }
        }
      }

      final nextOwnerUid =
          (nextOwnerDoc.data()['userId'] as String?) ?? nextOwnerDoc.id;

      await familyRef.update({'ownerId': nextOwnerUid});
      await nextOwnerDoc.reference.update({
        'isOwner': true,
        'role': 'Chủ hộ',
      });
    }

    // Nếu user vừa rời nhóm đang active thì chuyển sang nhóm khác (nếu còn)
    final userSnap = await _usersCol.doc(user.uid).get();
    if (userSnap.data()?['familyId'] == targetId) {
      await _usersCol.doc(user.uid).set({
        'familyId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    return true;
  }

  @override
  Future<bool> transferOwnership(String newOwnerUid) async {
    final user = _currentUser;
    if (user == null) return _fallback.transferOwnership(newOwnerUid);

    if (newOwnerUid.isEmpty || newOwnerUid == user.uid) {
      throw Exception('Vui lòng chọn một thành viên khác để chuyển quyền Chủ hộ.');
    }

    final activeId = await _ensureActiveFamilyId(user);
    final familyRef = _familiesCol.doc(activeId);
    final famSnap = await familyRef.get();
    if (!famSnap.exists) {
      throw Exception('Không tìm thấy nhóm gia đình hiện tại.');
    }

    final data = famSnap.data() ?? {};
    final ownerId = (data['ownerId'] as String?) ?? '';
    if (ownerId != user.uid) {
      throw Exception('Chỉ Chủ hộ hiện tại mới có quyền chuyển nhượng vị trí Chủ hộ.');
    }

    final memberIds = List<String>.from(data['memberIds'] ?? []);
    if (!memberIds.contains(newOwnerUid)) {
      throw Exception('Thành viên được chọn không còn trong nhóm này.');
    }

    final batch = _db.batch();
    batch.update(familyRef, {'ownerId': newOwnerUid});
    batch.set(
      familyRef.collection('members').doc(user.uid),
      {'isOwner': false, 'role': 'Thành viên'},
      SetOptions(merge: true),
    );
    batch.set(
      familyRef.collection('members').doc(newOwnerUid),
      {'isOwner': true, 'role': 'Chủ hộ'},
      SetOptions(merge: true),
    );
    await batch.commit();
    return true;
  }

  @override
  Future<void> updateGroupName(String newName, {String? iconKey}) async {
    final user = _currentUser;
    if (user == null) {
      return _fallback.updateGroupName(newName, iconKey: iconKey);
    }

    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;

    final activeId = await _ensureActiveFamilyId(user);
    final payload = <String, dynamic>{'name': trimmed};
    if (iconKey != null && iconKey.isNotEmpty) {
      payload['iconKey'] = iconKey;
    }
    await _familiesCol.doc(activeId).update(payload);
  }

  @override
  Future<void> updateCurrentUserName(String newName) async {
    final user = _currentUser;
    if (user == null) return _fallback.updateCurrentUserName(newName);

    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;

    // 1. Cập nhật trên FirebaseAuth
    await user.updateDisplayName(trimmed);
    await user.reload();

    // 2. Cập nhật trên collection users/{uid}
    await _usersCol.doc(user.uid).set({
      'displayName': trimmed,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // 3. Đồng bộ tên mới trong tất cả các nhóm gia đình user đang tham gia
    final myGroups =
        await _familiesCol.where('memberIds', arrayContains: user.uid).get();
    for (final doc in myGroups.docs) {
      await doc.reference.collection('members').doc(user.uid).set({
        'name': trimmed,
      }, SetOptions(merge: true));
    }
  }

  @override
  Future<void> updateCurrentUserAvatarColor(Color newColor) async {
    final user = _currentUser;
    if (user == null) return _fallback.updateCurrentUserAvatarColor(newColor);

    final colorInt = newColor.toARGB32();
    await _usersCol.doc(user.uid).set({
      'avatarColor': colorInt,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final myGroups =
        await _familiesCol.where('memberIds', arrayContains: user.uid).get();
    for (final doc in myGroups.docs) {
      await doc.reference.collection('members').doc(user.uid).set({
        'avatarColor': colorInt,
      }, SetOptions(merge: true));
    }
  }

  FamilyInvitationModel _invitationFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final createdTs = data['createdAt'];
    final createdAt =
        createdTs is Timestamp ? createdTs.toDate() : DateTime.now();

    return FamilyInvitationModel(
      id: doc.id,
      familyId: (data['familyId'] as String?) ?? '',
      familyName: (data['familyName'] as String?) ?? 'Nhóm gia đình',
      inviteCode: (data['inviteCode'] as String?) ?? '',
      invitedEmail: (data['invitedEmail'] as String?) ?? '',
      invitedByUid: (data['invitedBy'] as String?) ?? '',
      invitedByName: (data['invitedByName'] as String?) ?? 'Chủ hộ',
      status: (data['status'] as String?) ?? 'pending',
      createdAt: createdAt,
    );
  }

  @override
  Future<bool> inviteByEmail(String email) async {
    final user = _currentUser;
    if (user == null) return _fallback.inviteByEmail(email);

    final normalizedEmail = email.trim().toLowerCase();
    final myEmail = user.email?.trim().toLowerCase() ?? '';
    if (normalizedEmail == myEmail) {
      throw Exception('Bạn không thể tự mời chính mình.');
    }

    final group = await getFamilyGroup();

    // Kiểm tra người này đã ở trong nhóm chưa
    final alreadyMember = group.members.any(
      (m) => m.email.trim().toLowerCase() == normalizedEmail,
    );
    if (alreadyMember) {
      throw Exception('Tài khoản $normalizedEmail đã là thành viên của nhóm.');
    }

    // Kiểm tra đã gửi lời mời pending trùng lặp chưa
    final existingInvites = await _invitationsCol
        .where('familyId', isEqualTo: group.id)
        .where('invitedEmail', isEqualTo: normalizedEmail)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (existingInvites.docs.isNotEmpty) {
      throw Exception('Đã gửi lời mời tới $normalizedEmail và đang chờ xác nhận.');
    }

    // CHỈ tạo lời mời trạng thái 'pending' (người nhận sẽ tự Chấp nhận hoặc Từ chối)
    await _invitationsCol.add({
      'familyId': group.id,
      'familyName': group.name,
      'inviteCode': group.inviteCode,
      'invitedEmail': normalizedEmail,
      'invitedBy': user.uid,
      'invitedByName': _resolveDisplayName(user),
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return true;
  }

  @override
  Future<List<FamilyInvitationModel>> getReceivedInvitations() async {
    final user = _currentUser;
    if (user == null) return _fallback.getReceivedInvitations();

    final email = user.email?.trim().toLowerCase();
    if (email == null || email.isEmpty) return const [];

    final snap = await _invitationsCol
        .where('invitedEmail', isEqualTo: email)
        .where('status', isEqualTo: 'pending')
        .get();

    final list = snap.docs.map(_invitationFromDoc).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<List<FamilyInvitationModel>> getSentInvitations(String familyId) async {
    final user = _currentUser;
    if (user == null) return _fallback.getSentInvitations(familyId);

    final snap = await _invitationsCol
        .where('familyId', isEqualTo: familyId)
        .where('status', isEqualTo: 'pending')
        .get();

    final list = snap.docs.map(_invitationFromDoc).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> acceptInvitation(String invitationId) async {
    final user = _currentUser;
    if (user == null) return _fallback.acceptInvitation(invitationId);

    final invRef = _invitationsCol.doc(invitationId);
    final invSnap = await invRef.get();
    if (!invSnap.exists) {
      throw Exception('Lời mời không còn tồn tại hoặc đã bị thu hồi.');
    }

    final invData = invSnap.data() ?? {};
    final familyId = (invData['familyId'] as String?) ?? '';
    if (familyId.isEmpty) {
      throw Exception('Lời mời không hợp lệ.');
    }

    final familyRef = _familiesCol.doc(familyId);
    final famSnap = await familyRef.get();
    if (!famSnap.exists) {
      await invRef.update({'status': 'expired'});
      throw Exception('Nhóm gia đình này không còn tồn tại.');
    }

    final famData = famSnap.data() ?? {};
    final memberIds = List<String>.from(famData['memberIds'] ?? []);

    if (!memberIds.contains(user.uid)) {
      final displayName = _resolveDisplayName(user);
      final email = user.email?.trim().toLowerCase() ?? '';
      final colorValue = _pickColorForUid(user.uid);

      await familyRef.update({
        'memberIds': FieldValue.arrayUnion([user.uid]),
      });

      await familyRef.collection('members').doc(user.uid).set({
        'userId': user.uid,
        'name': displayName,
        'email': email,
        'role': 'Thành viên',
        'isOwner': false,
        'avatarColor': colorValue,
        'joinedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await invRef.update({
      'status': 'accepted',
      'respondedAt': FieldValue.serverTimestamp(),
    });

    await _usersCol.doc(user.uid).set({
      'familyId': familyId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> declineInvitation(String invitationId) async {
    final user = _currentUser;
    if (user == null) return _fallback.declineInvitation(invitationId);

    await _invitationsCol.doc(invitationId).update({
      'status': 'declined',
      'respondedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> cancelInvitation(String invitationId) async {
    final user = _currentUser;
    if (user == null) return _fallback.cancelInvitation(invitationId);

    await _invitationsCol.doc(invitationId).delete();
  }

  @override
  Future<bool> inviteByPhone(String phone) async {
    final user = _currentUser;
    if (user == null) return _fallback.inviteByPhone(phone);

    final group = await getFamilyGroup();

    await _invitationsCol.add({
      'familyId': group.id,
      'familyName': group.name,
      'inviteCode': group.inviteCode,
      'invitedPhone': phone.trim(),
      'invitedBy': user.uid,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return true;
  }

  @override
  Future<String> generateInviteLink(String method) async {
    final user = _currentUser;
    if (user == null) return _fallback.generateInviteLink(method);

    final group = await getFamilyGroup();
    return 'https://foodsave.app/join/${group.inviteCode}?method=$method';
  }

  @override
  Future<void> upgradeToPremium() async {
    final user = _currentUser;
    if (user == null) return _fallback.upgradeToPremium();

    final activeId = await _ensureActiveFamilyId(user);
    await _usersCol.doc(user.uid).set({
      'isPremium': true,
      'premiumUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _familiesCol.doc(activeId).update({
      'isPremium': true,
      'maxMembers': 999,
    });
  }

  @override
  Future<List<FoodModel>> getSharedFridgeData() {
    return _fallback.getSharedFridgeData();
  }
}
