// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'profile_avatar_type_enum.dart';

@immutable
final class PublicUserSchema {
  const PublicUserSchema({
    required this.dateCreated,
    required this.profileAvatarType,
    this.name = const Omittable.absent(),
    this.slug = const Omittable.absent(),
    this.isStaff,
    this.profileAvatarSeed,
    this.profileImage = const Omittable.absent(),
    this.circleCount = const Omittable.absent(),
  });

  factory PublicUserSchema.fromJson(Map<String, dynamic> json) {
    return PublicUserSchema(
      name: json.containsKey('name')
          ? Omittable(json['name'] as String?)
          : const Omittable.absent(),
      slug: json.containsKey('slug')
          ? Omittable(json['slug'] as String?)
          : const Omittable.absent(),
      isStaff: json['is_staff'] as bool?,
      profileAvatarSeed: json['profile_avatar_seed'] as String?,
      profileImage: json.containsKey('profile_image')
          ? Omittable(json['profile_image'] as String?)
          : const Omittable.absent(),
      dateCreated: DateTime.parse(json['date_created'] as String),
      profileAvatarType: ProfileAvatarTypeEnum.fromJson(
        json['profile_avatar_type'] as String,
      ),
      circleCount: json.containsKey('circle_count')
          ? Omittable(
              json['circle_count'] != null
                  ? (json['circle_count'] as num).toInt()
                  : null,
            )
          : const Omittable.absent(),
    );
  }

  final Omittable<String?> name;

  final Omittable<String?> slug;

  /// Designates whether the user can log into this admin site.
  final bool? isStaff;

  final String? profileAvatarSeed;

  /// Profile image, must be under 5mb. Will be cropped to a square.
  final Omittable<String?> profileImage;

  final DateTime dateCreated;

  final ProfileAvatarTypeEnum profileAvatarType;

  final Omittable<int?> circleCount;

  /// The value with the schema default applied when absent.
  bool get isStaffOrDefault {
    return isStaff ?? false;
  }

  Map<String, dynamic> toJson() {
    return {
      if (name.isPresent) 'name': name.value,
      if (slug.isPresent) 'slug': slug.value,
      'is_staff': ?isStaff,
      'profile_avatar_seed': ?profileAvatarSeed,
      if (profileImage.isPresent) 'profile_image': profileImage.value,
      'date_created': dateCreated.toIso8601String(),
      'profile_avatar_type': profileAvatarType.toJson(),
      if (circleCount.isPresent) 'circle_count': circleCount.value,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('date_created') &&
        json['date_created'] is String &&
        json.containsKey('profile_avatar_type');
  }

  PublicUserSchema copyWith({
    Omittable<String?>? name,
    Omittable<String?>? slug,
    bool? Function()? isStaff,
    String? Function()? profileAvatarSeed,
    Omittable<String?>? profileImage,
    DateTime? dateCreated,
    ProfileAvatarTypeEnum? profileAvatarType,
    Omittable<int?>? circleCount,
  }) {
    return PublicUserSchema(
      name: name ?? this.name,
      slug: slug ?? this.slug,
      isStaff: isStaff != null ? isStaff() : this.isStaff,
      profileAvatarSeed: profileAvatarSeed != null
          ? profileAvatarSeed()
          : this.profileAvatarSeed,
      profileImage: profileImage ?? this.profileImage,
      dateCreated: dateCreated ?? this.dateCreated,
      profileAvatarType: profileAvatarType ?? this.profileAvatarType,
      circleCount: circleCount ?? this.circleCount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PublicUserSchema &&
            name == other.name &&
            slug == other.slug &&
            isStaff == other.isStaff &&
            profileAvatarSeed == other.profileAvatarSeed &&
            profileImage == other.profileImage &&
            dateCreated == other.dateCreated &&
            profileAvatarType == other.profileAvatarType &&
            circleCount == other.circleCount;
  }

  @override
  int get hashCode {
    return Object.hash(
      name,
      slug,
      isStaff,
      profileAvatarSeed,
      profileImage,
      dateCreated,
      profileAvatarType,
      circleCount,
    );
  }

  @override
  String toString() {
    return 'PublicUserSchema(name: $name, slug: $slug, isStaff: $isStaff, profileAvatarSeed: $profileAvatarSeed, profileImage: $profileImage, dateCreated: $dateCreated, profileAvatarType: $profileAvatarType, circleCount: $circleCount)';
  }
}
