import 'package:flutter/material.dart';

class FamilyMemberModel {
  final String id;
  final String name;
  final String email;
  final String role; // 'Chủ hộ' or 'Thành viên'
  final String avatarLetter;
  final Color avatarBgColor;
  final bool isOwner;
  final bool isCurrentUser;
  final bool hasOwnPremium;
  final String? grantedPremiumByUid;
  final DateTime joinedDate;

  const FamilyMemberModel({
    required this.id,
    required this.name,
    this.email = '',
    required this.role,
    required this.avatarLetter,
    required this.avatarBgColor,
    this.isOwner = false,
    this.isCurrentUser = false,
    this.hasOwnPremium = false,
    this.grantedPremiumByUid,
    required this.joinedDate,
  });

  bool get hasEffectivePremium =>
      hasOwnPremium ||
      (grantedPremiumByUid != null && grantedPremiumByUid!.isNotEmpty);

  FamilyMemberModel copyWith({
    String? id,
    String? name,
    String? email,
    String? role,
    String? avatarLetter,
    Color? avatarBgColor,
    bool? isOwner,
    bool? isCurrentUser,
    bool? hasOwnPremium,
    String? grantedPremiumByUid,
    DateTime? joinedDate,
  }) {
    return FamilyMemberModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      avatarLetter: avatarLetter ?? this.avatarLetter,
      avatarBgColor: avatarBgColor ?? this.avatarBgColor,
      isOwner: isOwner ?? this.isOwner,
      isCurrentUser: isCurrentUser ?? this.isCurrentUser,
      hasOwnPremium: hasOwnPremium ?? this.hasOwnPremium,
      grantedPremiumByUid: grantedPremiumByUid ?? this.grantedPremiumByUid,
      joinedDate: joinedDate ?? this.joinedDate,
    );
  }
}

class FamilyGroupModel {
  final String id;
  final String name;
  final String inviteCode;
  final String ownerId;
  final int maxMembers;
  final bool isPremium;
  final List<FamilyMemberModel> members;

  const FamilyGroupModel({
    required this.id,
    required this.name,
    this.inviteCode = 'U4RGDP',
    this.ownerId = '',
    this.maxMembers = 999,
    this.isPremium = false,
    required this.members,
  });

  int get currentCount => members.length;
  // Mời thành viên vào nhóm tủ lạnh chung hoàn toàn miễn phí & không giới hạn
  bool get isFull => false;

  FamilyGroupModel copyWith({
    String? id,
    String? name,
    String? inviteCode,
    String? ownerId,
    int? maxMembers,
    bool? isPremium,
    List<FamilyMemberModel>? members,
  }) {
    return FamilyGroupModel(
      id: id ?? this.id,
      name: name ?? this.name,
      inviteCode: inviteCode ?? this.inviteCode,
      ownerId: ownerId ?? this.ownerId,
      maxMembers: maxMembers ?? this.maxMembers,
      isPremium: isPremium ?? this.isPremium,
      members: members ?? this.members,
    );
  }
}

class FamilyInvitationModel {
  final String id;
  final String familyId;
  final String familyName;
  final String inviteCode;
  final String invitedEmail;
  final String invitedByUid;
  final String invitedByName;
  final String status; // 'pending', 'accepted', 'declined'
  final DateTime createdAt;

  const FamilyInvitationModel({
    required this.id,
    required this.familyId,
    required this.familyName,
    required this.inviteCode,
    required this.invitedEmail,
    required this.invitedByUid,
    required this.invitedByName,
    this.status = 'pending',
    required this.createdAt,
  });
}
