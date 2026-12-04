import 'package:flutter/material.dart';
import '../../../data/models/family_member_model.dart';
import '../../../data/repositories/family_repository.dart';
import '../../../data/repositories/firestore_family_repository.dart';
import '../../../data/repositories/firestore_payment_service.dart';

class FamilyViewModel extends ChangeNotifier {
  final IFamilyRepository _familyRepository;
  final FirestorePaymentService _paymentService;

  FamilyViewModel({
    IFamilyRepository? familyRepository,
    FirestorePaymentService? paymentService,
  })  : _familyRepository = familyRepository ?? FirestoreFamilyRepository(),
        _paymentService = paymentService ?? FirestorePaymentService();

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  FamilyGroupModel? _familyGroup;
  FamilyGroupModel? get familyGroup => _familyGroup;

  List<FamilyGroupModel> _userGroups = [];
  List<FamilyGroupModel> get userGroups => _userGroups;

  List<FamilyInvitationModel> _receivedInvitations = [];
  List<FamilyInvitationModel> get receivedInvitations => _receivedInvitations;

  List<FamilyInvitationModel> _sentInvitations = [];
  List<FamilyInvitationModel> get sentInvitations => _sentInvitations;

  PremiumSubscriptionInfo _subscription = const PremiumSubscriptionInfo();
  PremiumSubscriptionInfo get subscription => _subscription;

  bool get userIsPremium =>
      _subscription.isPremium || (_familyGroup?.isPremium ?? false);

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<void> loadFamilyGroup() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _familyGroup = await _familyRepository.getFamilyGroup();
      _userGroups = await _familyRepository.getUserFamilyGroups();
      _receivedInvitations = await _familyRepository.getReceivedInvitations();
      _subscription = await _paymentService.loadSubscriptionInfo();
      if (_familyGroup != null) {
        _sentInvitations =
            await _familyRepository.getSentInvitations(_familyGroup!.id);
      } else {
        _sentInvitations = [];
      }
    } catch (e) {
      _errorMessage = _cleanError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectGroup(String groupId) async {
    try {
      await _familyRepository.selectActiveGroup(groupId);
      await loadFamilyGroup();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<String?> joinGroupByCode(String inviteCode) async {
    try {
      final joined = await _familyRepository.joinGroupByCode(inviteCode);
      await loadFamilyGroup();
      _statusMessage = 'Đã tham gia nhóm "${joined.name}" thành công!';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  Future<String?> createGroup(
    String name, {
    String iconKey = FamilyGroupIcons.defaultKey,
  }) async {
    try {
      final created = await _familyRepository.createGroup(
        name,
        iconKey: iconKey,
      );
      await loadFamilyGroup();
      _statusMessage = 'Đã tạo nhóm "${created.name}" thành công!';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  Future<bool> removeMember(String memberId) async {
    try {
      final success = await _familyRepository.removeMember(memberId);
      if (success) {
        await loadFamilyGroup();
        _statusMessage = 'Đã xóa thành viên khỏi gia đình';
        notifyListeners();
      }
      return success;
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteGroup() async {
    try {
      final success = await _familyRepository.deleteGroup();
      if (success) {
        await loadFamilyGroup();
        _statusMessage = 'Đã xóa nhóm gia đình thành công';
        notifyListeners();
      }
      return success;
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> leaveGroup({String? groupId, String? newOwnerUid}) async {
    try {
      final success = await _familyRepository.leaveGroup(
        groupId: groupId,
        newOwnerUid: newOwnerUid,
      );
      if (success) {
        await loadFamilyGroup();
        _statusMessage = 'Đã rời khỏi nhóm gia đình';
        notifyListeners();
      }
      return success;
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
      return false;
    }
  }

  /// Rời nhiều nhóm gia đình cùng lúc (từ mục Rời nhóm trong Cài đặt).
  Future<int> leaveMultipleGroups(List<String> groupIds) async {
    int leftCount = 0;
    try {
      for (final id in groupIds) {
        final ok = await _familyRepository.leaveGroup(groupId: id);
        if (ok) leftCount++;
      }
      await loadFamilyGroup();
      if (leftCount > 0) {
        _statusMessage = 'Đã rời $leftCount nhóm gia đình thành công';
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
    return leftCount;
  }

  /// Chủ hộ nhường vị trí Chủ hộ cho thành viên khác nhưng vẫn ở lại trong nhóm.
  Future<String?> transferOwnership(String newOwnerUid) async {
    try {
      final ok = await _familyRepository.transferOwnership(newOwnerUid);
      if (ok) {
        await loadFamilyGroup();
        _statusMessage = 'Đã chuyển quyền Chủ hộ thành công!';
        notifyListeners();
        return null;
      }
      return 'Không thể chuyển quyền Chủ hộ lúc này.';
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  /// Chủ gói Premium Gia đình cấp 1 suất cho [recipientUid].
  Future<String?> grantPremiumSeat(String recipientUid) async {
    final famId = _familyGroup?.id;
    if (famId == null || famId.isEmpty) {
      return 'Không tìm thấy nhóm gia đình hiện tại.';
    }
    try {
      await _paymentService.grantPremiumSeat(
        recipientUid: recipientUid,
        familyId: famId,
      );
      await loadFamilyGroup();
      _statusMessage = 'Đã cấp suất Premium cho thành viên thành công!';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  /// Thu hồi suất Premium đã cấp cho [recipientUid].
  Future<String?> revokePremiumSeat(String recipientUid) async {
    try {
      await _paymentService.revokePremiumSeat(recipientUid: recipientUid);
      await loadFamilyGroup();
      _statusMessage = 'Đã thu hồi suất Premium thành công!';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  Future<String?> tryInvite(String method) async {
    try {
      final link = await _familyRepository.generateInviteLink(method);
      return link;
    } catch (e) {
      return null;
    }
  }

  Future<bool> inviteByPhone(String phone) async {
    try {
      final success = await _familyRepository.inviteByPhone(phone);
      if (success) {
        await loadFamilyGroup();
        _statusMessage = 'Đã gửi lời mời tới $phone';
        notifyListeners();
      }
      return success;
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
      return false;
    }
  }

  /// Trả về `null` nếu gửi lời mời thành công, ngược lại trả về thông báo lỗi.
  Future<String?> inviteByEmail(String email) async {
    try {
      final success = await _familyRepository.inviteByEmail(email);
      if (!success) {
        return 'Nhóm đã đạt giới hạn thành viên của gói miễn phí.';
      }
      await loadFamilyGroup();
      _statusMessage = 'Đã gửi lời mời tới $email (đang chờ xác nhận)';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  Future<String?> acceptInvitation(String invitationId) async {
    try {
      await _familyRepository.acceptInvitation(invitationId);
      await loadFamilyGroup();
      _statusMessage = 'Đã chấp nhận lời mời và tham gia nhóm!';
      notifyListeners();
      return null;
    } catch (e) {
      final msg = _cleanError(e);
      _errorMessage = msg;
      notifyListeners();
      return msg;
    }
  }

  Future<void> declineInvitation(String invitationId) async {
    try {
      await _familyRepository.declineInvitation(invitationId);
      await loadFamilyGroup();
      _statusMessage = 'Đã từ chối lời mời';
      notifyListeners();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> cancelInvitation(String invitationId) async {
    try {
      await _familyRepository.cancelInvitation(invitationId);
      await loadFamilyGroup();
      _statusMessage = 'Đã hủy lời mời';
      notifyListeners();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> updateGroupName(String newName, {String? iconKey}) async {
    try {
      await _familyRepository.updateGroupName(newName, iconKey: iconKey);
      await loadFamilyGroup();
      _statusMessage = 'Đã cập nhật nhóm "$newName"';
      notifyListeners();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> updateCurrentUserName(String newName) async {
    try {
      await _familyRepository.updateCurrentUserName(newName);
      await loadFamilyGroup();
      _statusMessage = 'Đã cập nhật tên thành "$newName"';
      notifyListeners();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> updateCurrentUserAvatarColor(Color newColor) async {
    try {
      await _familyRepository.updateCurrentUserAvatarColor(newColor);
      await loadFamilyGroup();
      notifyListeners();
    } catch (e) {
      _errorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  String _cleanError(Object e) {
    final text = e.toString();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }
}
