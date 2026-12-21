/// Sample sessions for the production Home and Sessions catalog copies.
/// Photos are bundled catalog assets, so the stories render offline.
library;

const _sessionsAssets = 'assets/design/sessions';
const _entryAssets = 'assets/design/session_entry';

const catalogPhotoCouch = '$_sessionsAssets/photo-couch.jpg';
const catalogPhotoDesk = '$_sessionsAssets/photo-desk.jpg';
const catalogPhotoMother = '$_sessionsAssets/photo-mother.jpg';
const catalogPhotoToy = '$_sessionsAssets/photo-toy.jpg';
const catalogPhotoHero = '$_entryAssets/hero.jpg';
const catalogPhotoSimilar = '$_entryAssets/similar.jpg';

const catalogOngoingSessionTitle = 'TOT-1582 camera button styling';

/// One session as the Home and Sessions cards show it.
class CatalogSession {
  const CatalogSession({
    required this.spaceTitle,
    required this.sessionTitle,
    required this.category,
    required this.keeperName,
    required this.photo,
    required this.start,
    required this.seatsLeft,
    this.attending = false,
  });

  final String spaceTitle;
  final String sessionTitle;
  final String category;
  final String keeperName;
  final String photo;
  final DateTime start;
  final int seatsLeft;
  final bool attending;
}

DateTime _at(int daysFromToday, int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + daysFromToday, hour, minute);
}

/// The returning member's next session, shown on Home.
CatalogSession catalogNextSession() => CatalogSession(
  spaceTitle: 'Finding Belonging',
  sessionTitle: 'Finding Belonging #14',
  category: 'Connection',
  keeperName: 'Jesse Wilson',
  photo: catalogPhotoHero,
  start: _at(1, 16, 0),
  seatsLeft: 2,
  attending: true,
);

/// Upcoming sessions on Home and in the Sessions tab.
List<CatalogSession> catalogUpcomingSessions() => [
  CatalogSession(
    spaceTitle: 'Finding Belonging',
    sessionTitle: 'Finding Belonging #14',
    category: 'Connection',
    keeperName: 'Jesse Wilson',
    photo: catalogPhotoHero,
    start: _at(0, 16, 0),
    seatsLeft: 2,
  ),
  CatalogSession(
    spaceTitle: 'Creative Reflection',
    sessionTitle: 'Creative Reflection #14',
    category: 'Caregiving',
    keeperName: 'Theodore Duffy',
    photo: catalogPhotoSimilar,
    start: _at(0, 16, 0),
    seatsLeft: 2,
  ),
  CatalogSession(
    spaceTitle: 'Gentle Parenting Circle',
    sessionTitle: 'Bedtime routines that stick',
    category: 'Caregiving',
    keeperName: 'Maria Lopez',
    photo: catalogPhotoMother,
    start: _at(1, 10, 30),
    seatsLeft: 4,
    attending: true,
  ),
  CatalogSession(
    spaceTitle: 'Grief and Loss',
    sessionTitle: 'Holding space for change',
    category: 'Grief and Loss',
    keeperName: 'Vanessa Reed',
    photo: catalogPhotoCouch,
    start: _at(1, 18, 0),
    seatsLeft: 1,
  ),
  CatalogSession(
    spaceTitle: 'Quiet Mornings',
    sessionTitle: 'Starting the day slowly',
    category: 'Connection',
    keeperName: 'Jesse Wilson',
    photo: catalogPhotoDesk,
    start: _at(2, 8, 0),
    seatsLeft: 6,
  ),
  CatalogSession(
    spaceTitle: 'Play and Connect',
    sessionTitle: 'Playing together again',
    category: 'Caregiving',
    keeperName: 'Theodore Duffy',
    photo: catalogPhotoToy,
    start: _at(2, 15, 0),
    seatsLeft: 3,
  ),
  CatalogSession(
    spaceTitle: 'Creative Reflection',
    sessionTitle: 'Creative Reflection #15',
    category: 'Caregiving',
    keeperName: 'Theodore Duffy',
    photo: catalogPhotoSimilar,
    start: _at(3, 16, 0),
    seatsLeft: 5,
  ),
  CatalogSession(
    spaceTitle: 'Finding Belonging',
    sessionTitle: 'Finding Belonging #15',
    category: 'Connection',
    keeperName: 'Jesse Wilson',
    photo: catalogPhotoHero,
    start: _at(4, 16, 0),
    seatsLeft: 2,
  ),
];

const catalogCategories = ['Caregiving', 'Connection', 'Grief and Loss'];

/// The blog post on Home.
class CatalogBlogPost {
  const CatalogBlogPost({
    required this.title,
    required this.subtitle,
    required this.authorName,
    required this.readTime,
    required this.published,
    required this.photo,
  });

  final String title;
  final String subtitle;
  final String authorName;
  final int readTime;
  final DateTime published;
  final String photo;
}

final catalogBlogPost = CatalogBlogPost(
  title: 'Why small circles help us feel heard',
  subtitle:
      'What happens when a handful of people slow down and listen to each '
      'other.',
  authorName: 'Heather Gressett',
  readTime: 4,
  published: DateTime(2026, 11, 18),
  photo: catalogPhotoCouch,
);
