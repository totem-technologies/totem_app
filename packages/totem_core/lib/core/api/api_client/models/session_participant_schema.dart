// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class SessionParticipantSchema {
  const SessionParticipantSchema({
    required this.name,
    required this.slug,
    required this.profileAvatarSeed,
    required this.profileImage,
  });

  factory SessionParticipantSchema.fromJson(Map<String, dynamic> json) {
    return SessionParticipantSchema(
      name: json['name'] as String,
      slug: json['slug'] as String?,
      profileAvatarSeed: json['profile_avatar_seed'] as String?,
      profileImage: json['profile_image'] as String?,
    );
  }

  final String name;

  final String? slug;

  final String? profileAvatarSeed;

  final String? profileImage;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'slug': slug,
      'profile_avatar_seed': profileAvatarSeed,
      'profile_image': profileImage,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('name') &&
        json['name'] is String &&
        json.containsKey('slug') &&
        (json['slug'] == null || json['slug'] is String) &&
        json.containsKey('profile_avatar_seed') &&
        (json['profile_avatar_seed'] == null ||
            json['profile_avatar_seed'] is String) &&
        json.containsKey('profile_image') &&
        (json['profile_image'] == null || json['profile_image'] is String);
  }

  SessionParticipantSchema copyWith({
    String? name,
    String? Function()? slug,
    String? Function()? profileAvatarSeed,
    String? Function()? profileImage,
  }) {
    return SessionParticipantSchema(
      name: name ?? this.name,
      slug: slug != null ? slug() : this.slug,
      profileAvatarSeed: profileAvatarSeed != null
          ? profileAvatarSeed()
          : this.profileAvatarSeed,
      profileImage: profileImage != null ? profileImage() : this.profileImage,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SessionParticipantSchema &&
            name == other.name &&
            slug == other.slug &&
            profileAvatarSeed == other.profileAvatarSeed &&
            profileImage == other.profileImage;
  }

  @override
  int get hashCode {
    return Object.hash(name, slug, profileAvatarSeed, profileImage);
  }

  @override
  String toString() {
    return 'SessionParticipantSchema(name: $name, slug: $slug, profileAvatarSeed: $profileAvatarSeed, profileImage: $profileImage)';
  }
}
