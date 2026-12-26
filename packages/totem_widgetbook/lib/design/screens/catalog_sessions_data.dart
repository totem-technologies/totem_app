import 'package:flutter/widgets.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';

/// Sample data for Home and Sessions Widgetbook stories.
///
/// Photos are bundled catalog assets resolved via [catalogImageResolver] so
/// stories render offline without network calls.
const _sessionsAssets = 'assets/design/sessions';
const _entryAssets = 'assets/design/session_entry';

const catalogPhotoCouch = '$_sessionsAssets/photo-couch.jpg';
const catalogPhotoDesk = '$_sessionsAssets/photo-desk.jpg';
const catalogPhotoMother = '$_sessionsAssets/photo-mother.jpg';
const catalogPhotoToy = '$_sessionsAssets/photo-toy.jpg';
const catalogPhotoHero = '$_entryAssets/hero.jpg';
const catalogPhotoSimilar = '$_entryAssets/similar.jpg';

const _bundledAssets = {
  catalogPhotoCouch,
  catalogPhotoDesk,
  catalogPhotoMother,
  catalogPhotoToy,
  catalogPhotoHero,
  catalogPhotoSimilar,
};

ImageProvider? catalogImageResolver(String? imageUrl) {
  if (imageUrl != null && _bundledAssets.contains(imageUrl)) {
    return AssetImage(imageUrl);
  }
  return null;
}

PublicUserSchema _keeper(String name, String slug) =>
    PublicUserSchema.fromJson({
      'profile_avatar_type': 'TD',
      'date_created': '2025-01-01T00:00:00Z',
      'name': name,
      'slug': slug,
      'profile_avatar_seed': slug,
    });

DateTime _at(int daysFromToday, int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + daysFromToday, hour, minute);
}

UpcomingSessionData catalogNextSession() => UpcomingSessionData(
  sessionSlug: 'finding-belonging-14',
  sessionTitle: 'Finding Belonging #14',
  spaceSlug: 'finding-belonging',
  spaceTitle: 'Finding Belonging',
  category: 'Connection',
  imageUrl: catalogPhotoHero,
  author: _keeper('Jesse Wilson', 'jesse-wilson'),
  start: _at(1, 16, 0),
  seatsLeft: 2,
  attending: true,
);

List<UpcomingSessionData> catalogUpcomingSessions() => [
  UpcomingSessionData(
    sessionSlug: 'finding-belonging-14',
    sessionTitle: 'Finding Belonging #14',
    spaceSlug: 'finding-belonging',
    spaceTitle: 'Finding Belonging',
    category: 'Connection',
    imageUrl: catalogPhotoHero,
    author: _keeper('Jesse Wilson', 'jesse-wilson'),
    start: _at(0, 16, 0),
    seatsLeft: 2,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'creative-reflection-14',
    sessionTitle: 'Creative Reflection #14',
    spaceSlug: 'creative-reflection',
    spaceTitle: 'Creative Reflection',
    category: 'Caregiving',
    imageUrl: catalogPhotoSimilar,
    author: _keeper('Theodore Duffy', 'theodore-duffy'),
    start: _at(0, 16, 0),
    seatsLeft: 2,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'gentle-parenting-1',
    sessionTitle: 'Bedtime routines that stick',
    spaceSlug: 'gentle-parenting-circle',
    spaceTitle: 'Gentle Parenting Circle',
    category: 'Caregiving',
    imageUrl: catalogPhotoMother,
    author: _keeper('Maria Lopez', 'maria-lopez'),
    start: _at(1, 10, 30),
    seatsLeft: 4,
    attending: true,
  ),
  UpcomingSessionData(
    sessionSlug: 'grief-and-loss-1',
    sessionTitle: 'Holding space for change',
    spaceSlug: 'grief-and-loss',
    spaceTitle: 'Grief and Loss',
    category: 'Grief and Loss',
    imageUrl: catalogPhotoCouch,
    author: _keeper('Vanessa Reed', 'vanessa-reed'),
    start: _at(1, 18, 0),
    seatsLeft: 1,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'quiet-mornings-1',
    sessionTitle: 'Starting the day slowly',
    spaceSlug: 'quiet-mornings',
    spaceTitle: 'Quiet Mornings',
    category: 'Connection',
    imageUrl: catalogPhotoDesk,
    author: _keeper('Jesse Wilson', 'jesse-wilson'),
    start: _at(2, 8, 0),
    seatsLeft: 6,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'play-and-connect-1',
    sessionTitle: 'Playing together again',
    spaceSlug: 'play-and-connect',
    spaceTitle: 'Play and Connect',
    category: 'Caregiving',
    imageUrl: catalogPhotoToy,
    author: _keeper('Theodore Duffy', 'theodore-duffy'),
    start: _at(2, 15, 0),
    seatsLeft: 3,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'creative-reflection-15',
    sessionTitle: 'Creative Reflection #15',
    spaceSlug: 'creative-reflection',
    spaceTitle: 'Creative Reflection',
    category: 'Caregiving',
    imageUrl: catalogPhotoSimilar,
    author: _keeper('Theodore Duffy', 'theodore-duffy'),
    start: _at(3, 16, 0),
    seatsLeft: 5,
    attending: false,
  ),
  UpcomingSessionData(
    sessionSlug: 'finding-belonging-15',
    sessionTitle: 'Finding Belonging #15',
    spaceSlug: 'finding-belonging',
    spaceTitle: 'Finding Belonging',
    category: 'Connection',
    imageUrl: catalogPhotoHero,
    author: _keeper('Jesse Wilson', 'jesse-wilson'),
    start: _at(4, 16, 0),
    seatsLeft: 2,
    attending: false,
  ),
];

const catalogCategories = ['Caregiving', 'Connection', 'Grief and Loss'];

final catalogBlogPost = BlogPostListSchema.fromJson({
  'title': 'Why small circles help us feel heard',
  'subtitle':
      'What happens when a handful of people slow down and listen to each '
      'other.',
  'slug': 'why-small-circles-help-us-feel-heard',
  'header_image_url': catalogPhotoCouch,
  'read_time': 4,
  'publish': true,
  'date_published': '2026-11-18T00:00:00Z',
  'author': {
    'profile_avatar_type': 'TD',
    'date_created': '2025-01-01T00:00:00Z',
    'name': 'Heather Gressett',
    'slug': 'heather-gressett',
    'profile_avatar_seed': 'heather-gressett',
  },
});
