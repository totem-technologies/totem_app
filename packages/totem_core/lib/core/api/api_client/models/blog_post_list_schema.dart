// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'public_user_schema.dart';

@immutable
final class BlogPostListSchema {
  const BlogPostListSchema({
    required this.title,
    this.subtitle = const Omittable.absent(),
    this.datePublished,
    this.slug = const Omittable.absent(),
    this.publish,
    this.readTime,
    this.summary = const Omittable.absent(),
    this.author = const Omittable.absent(),
    this.headerImageUrl = const Omittable.absent(),
  });

  factory BlogPostListSchema.fromJson(Map<String, dynamic> json) {
    return BlogPostListSchema(
      title: json['title'] as String,
      subtitle: json.containsKey('subtitle')
          ? Omittable(json['subtitle'] as String?)
          : const Omittable.absent(),
      datePublished: json['date_published'] != null
          ? DateTime.parse(json['date_published'] as String)
          : null,
      slug: json.containsKey('slug')
          ? Omittable(json['slug'] as String?)
          : const Omittable.absent(),
      publish: json['publish'] as bool?,
      readTime: json['read_time'] != null
          ? (json['read_time'] as num).toInt()
          : null,
      summary: json.containsKey('summary')
          ? Omittable(json['summary'] as String?)
          : const Omittable.absent(),
      author: json.containsKey('author')
          ? Omittable(
              json['author'] != null
                  ? PublicUserSchema.fromJson(
                      json['author'] as Map<String, dynamic>,
                    )
                  : null,
            )
          : const Omittable.absent(),
      headerImageUrl: json.containsKey('header_image_url')
          ? Omittable(json['header_image_url'] as String?)
          : const Omittable.absent(),
    );
  }

  final String title;

  final Omittable<String?> subtitle;

  final DateTime? datePublished;

  final Omittable<String?> slug;

  final bool? publish;

  /// Estimated reading time in minutes (auto-calculated)
  final int? readTime;

  /// Short summary of the blog post to show in list pages. No Markdown allowed. Max 2000 characters.
  final Omittable<String?> summary;

  final Omittable<PublicUserSchema?> author;

  final Omittable<String?> headerImageUrl;

  /// The value with the schema default applied when absent.
  bool get publishOrDefault {
    return publish ?? false;
  }

  /// The value with the schema default applied when absent.
  int get readTimeOrDefault {
    return readTime ?? 1;
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      if (subtitle.isPresent) 'subtitle': subtitle.value,
      if (datePublished != null)
        'date_published': datePublished?.toIso8601String(),
      if (slug.isPresent) 'slug': slug.value,
      'publish': ?publish,
      'read_time': ?readTime,
      if (summary.isPresent) 'summary': summary.value,
      if (author.isPresent) 'author': author.value?.toJson(),
      if (headerImageUrl.isPresent) 'header_image_url': headerImageUrl.value,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('title') && json['title'] is String;
  }

  BlogPostListSchema copyWith({
    String? title,
    Omittable<String?>? subtitle,
    DateTime? Function()? datePublished,
    Omittable<String?>? slug,
    bool? Function()? publish,
    int? Function()? readTime,
    Omittable<String?>? summary,
    Omittable<PublicUserSchema?>? author,
    Omittable<String?>? headerImageUrl,
  }) {
    return BlogPostListSchema(
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      datePublished: datePublished != null
          ? datePublished()
          : this.datePublished,
      slug: slug ?? this.slug,
      publish: publish != null ? publish() : this.publish,
      readTime: readTime != null ? readTime() : this.readTime,
      summary: summary ?? this.summary,
      author: author ?? this.author,
      headerImageUrl: headerImageUrl ?? this.headerImageUrl,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BlogPostListSchema &&
            title == other.title &&
            subtitle == other.subtitle &&
            datePublished == other.datePublished &&
            slug == other.slug &&
            publish == other.publish &&
            readTime == other.readTime &&
            summary == other.summary &&
            author == other.author &&
            headerImageUrl == other.headerImageUrl;
  }

  @override
  int get hashCode {
    return Object.hash(
      title,
      subtitle,
      datePublished,
      slug,
      publish,
      readTime,
      summary,
      author,
      headerImageUrl,
    );
  }

  @override
  String toString() {
    return 'BlogPostListSchema(title: $title, subtitle: $subtitle, datePublished: $datePublished, slug: $slug, publish: $publish, readTime: $readTime, summary: $summary, author: $author, headerImageUrl: $headerImageUrl)';
  }
}
