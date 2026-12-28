// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class RecipientSchema {
  const RecipientSchema({
    required this.name,
    required this.slug,
    required this.profileAvatarSeed,
    required this.profileImage,
    required this.recentSessionTitle,
    required this.recentSessionStart,
    required this.recentSessionSlug,
    required this.allowedActions,
  });

  factory RecipientSchema.fromJson(Map<String, dynamic> json) {
    return RecipientSchema(
      name: json['name'] as String,
      slug: json['slug'] as String?,
      profileAvatarSeed: json['profile_avatar_seed'] as String?,
      profileImage: json['profile_image'] as String?,
      recentSessionTitle: json['recent_session_title'] as String?,
      recentSessionStart: json['recent_session_start'] != null
          ? DateTime.parse(json['recent_session_start'] as String)
          : null,
      recentSessionSlug: json['recent_session_slug'] as String?,
      allowedActions: (json['allowed_actions'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );
  }

  final String name;

  final String? slug;

  final String? profileAvatarSeed;

  final String? profileImage;

  final String? recentSessionTitle;

  final DateTime? recentSessionStart;

  final String? recentSessionSlug;

  final List<String> allowedActions;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'slug': slug,
      'profile_avatar_seed': profileAvatarSeed,
      'profile_image': profileImage,
      'recent_session_title': recentSessionTitle,
      'recent_session_start': recentSessionStart?.toIso8601String(),
      'recent_session_slug': recentSessionSlug,
      'allowed_actions': allowedActions,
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
        (json['profile_image'] == null || json['profile_image'] is String) &&
        json.containsKey('recent_session_title') &&
        (json['recent_session_title'] == null ||
            json['recent_session_title'] is String) &&
        json.containsKey('recent_session_start') &&
        (json['recent_session_start'] == null ||
            json['recent_session_start'] is String) &&
        json.containsKey('recent_session_slug') &&
        (json['recent_session_slug'] == null ||
            json['recent_session_slug'] is String) &&
        json.containsKey('allowed_actions');
  }

  RecipientSchema copyWith({
    String? name,
    String? Function()? slug,
    String? Function()? profileAvatarSeed,
    String? Function()? profileImage,
    String? Function()? recentSessionTitle,
    DateTime? Function()? recentSessionStart,
    String? Function()? recentSessionSlug,
    List<String>? allowedActions,
  }) {
    return RecipientSchema(
      name: name ?? this.name,
      slug: slug != null ? slug() : this.slug,
      profileAvatarSeed: profileAvatarSeed != null
          ? profileAvatarSeed()
          : this.profileAvatarSeed,
      profileImage: profileImage != null ? profileImage() : this.profileImage,
      recentSessionTitle: recentSessionTitle != null
          ? recentSessionTitle()
          : this.recentSessionTitle,
      recentSessionStart: recentSessionStart != null
          ? recentSessionStart()
          : this.recentSessionStart,
      recentSessionSlug: recentSessionSlug != null
          ? recentSessionSlug()
          : this.recentSessionSlug,
      allowedActions: allowedActions ?? this.allowedActions,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is RecipientSchema &&
            name == other.name &&
            slug == other.slug &&
            profileAvatarSeed == other.profileAvatarSeed &&
            profileImage == other.profileImage &&
            recentSessionTitle == other.recentSessionTitle &&
            recentSessionStart == other.recentSessionStart &&
            recentSessionSlug == other.recentSessionSlug &&
            listEquals(allowedActions, other.allowedActions);
  }

  @override
  int get hashCode {
    return Object.hash(
      name,
      slug,
      profileAvatarSeed,
      profileImage,
      recentSessionTitle,
      recentSessionStart,
      recentSessionSlug,
      Object.hashAll(allowedActions),
    );
  }

  @override
  String toString() {
    return 'RecipientSchema(name: $name, slug: $slug, profileAvatarSeed: $profileAvatarSeed, profileImage: $profileImage, recentSessionTitle: $recentSessionTitle, recentSessionStart: $recentSessionStart, recentSessionSlug: $recentSessionSlug, allowedActions: $allowedActions)';
  }
}
