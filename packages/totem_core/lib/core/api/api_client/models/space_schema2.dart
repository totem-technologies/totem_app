// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'public_user_schema.dart';

@immutable
final class SpaceSchema2 {
  const SpaceSchema2({
    required this.title,
    required this.dateCreated,
    required this.dateModified,
    required this.subtitle,
    required this.author,
    this.slug = const Omittable.absent(),
  });

  factory SpaceSchema2.fromJson(Map<String, dynamic> json) {
    return SpaceSchema2(
      title: json['title'] as String,
      slug: json.containsKey('slug')
          ? Omittable(json['slug'] as String?)
          : const Omittable.absent(),
      dateCreated: DateTime.parse(json['date_created'] as String),
      dateModified: DateTime.parse(json['date_modified'] as String),
      subtitle: json['subtitle'] as String,
      author: PublicUserSchema.fromJson(json['author'] as Map<String, dynamic>),
    );
  }

  final String title;

  final Omittable<String?> slug;

  final DateTime dateCreated;

  final DateTime dateModified;

  final String subtitle;

  final PublicUserSchema author;

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      if (slug.isPresent) 'slug': slug.value,
      'date_created': dateCreated.toIso8601String(),
      'date_modified': dateModified.toIso8601String(),
      'subtitle': subtitle,
      'author': author.toJson(),
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('title') &&
        json['title'] is String &&
        json.containsKey('date_created') &&
        json['date_created'] is String &&
        json.containsKey('date_modified') &&
        json['date_modified'] is String &&
        json.containsKey('subtitle') &&
        json['subtitle'] is String &&
        json.containsKey('author');
  }

  SpaceSchema2 copyWith({
    String? title,
    Omittable<String?>? slug,
    DateTime? dateCreated,
    DateTime? dateModified,
    String? subtitle,
    PublicUserSchema? author,
  }) {
    return SpaceSchema2(
      title: title ?? this.title,
      slug: slug ?? this.slug,
      dateCreated: dateCreated ?? this.dateCreated,
      dateModified: dateModified ?? this.dateModified,
      subtitle: subtitle ?? this.subtitle,
      author: author ?? this.author,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SpaceSchema2 &&
            title == other.title &&
            slug == other.slug &&
            dateCreated == other.dateCreated &&
            dateModified == other.dateModified &&
            subtitle == other.subtitle &&
            author == other.author;
  }

  @override
  int get hashCode {
    return Object.hash(
      title,
      slug,
      dateCreated,
      dateModified,
      subtitle,
      author,
    );
  }

  @override
  String toString() {
    return 'SpaceSchema2(title: $title, slug: $slug, dateCreated: $dateCreated, dateModified: $dateModified, subtitle: $subtitle, author: $author)';
  }
}
