import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/features/home/screens/home_view.dart';
import 'package:totem_core/features/home/widgets/next_session_card.dart';
import 'package:totem_core/features/spaces/screens/spaces_discovery_view.dart';
import 'package:totem_core/features/spaces/widgets/session_card.dart';
import 'package:totem_core/features/spaces/widgets/session_date_group.dart';
import 'package:totem_core/shared/widgets/totem_image.dart';

PublicUserSchema _keeper(String name, String slug) =>
    PublicUserSchema.fromJson({
      'profile_avatar_type': 'TD',
      'date_created': '2025-01-01T00:00:00Z',
      'name': name,
      'slug': slug,
      'profile_avatar_seed': slug,
    });

List<UpcomingSessionData> _sampleSessions() {
  final today = DateTime(2026, 12, 26, 10);
  return [
    for (var i = 0; i < 6; i++)
      UpcomingSessionData(
        sessionSlug: 'session-$i',
        sessionTitle: 'Mindful Circle Session #${i + 1} with a Longer Title',
        spaceSlug: 'space-$i',
        spaceTitle: 'Finding Belonging Space',
        category: i.isEven ? 'Connection' : 'Caregiving',
        imageUrl: null,
        author: _keeper('Jesse Wilson', 'jesse-wilson'),
        start: today.add(Duration(days: i ~/ 2, hours: i)),
        seatsLeft: 3,
        attending: i == 0,
      ),
  ];
}

BlogPostListSchema _sampleBlog() => BlogPostListSchema.fromJson(const {
  'title': 'Why small circles help us feel heard even with very long titles',
  'subtitle':
      'What happens when a handful of people slow down and listen carefully to '
      'each other in a quiet room.',
  'slug': 'why-small-circles-help',
  'header_image_url': null,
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

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('SpacesDiscoveryView responsive layout', () {
    testWidgets(
      'landscape phone (844x390) keeps the date-grouped phone list',
      // AutoSizeText inside DateIndicator (third-party auto_size_text) leaks
      // internal TextPainters during sizing.
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        notDisposed: {'TextPainter': null},
      ),
      (tester) async {
        _setViewport(tester, const Size(844, 390));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SpacesDiscoveryView(
                  sessions: _sampleSessions(),
                  categories: const ['Caregiving', 'Connection'],
                  selectedCategory: null,
                  isMySessionsSelected: false,
                  onCategorySelected: (_) {},
                  onMySessionsTapped: () {},
                  today: DateTime(2026, 12, 26),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        check(find.byType(SliverStickyDateGroup).evaluate()).isNotEmpty();
        check(find.byType(GridView).evaluate()).isEmpty();
        check(tester.takeException()).isNull();
      },
    );

    testWidgets(
      'portrait tablet (768x1024) renders a 2-column grid without sticky dates',
      (tester) async {
        _setViewport(tester, const Size(768, 1024));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SpacesDiscoveryView(
                  sessions: _sampleSessions(),
                  categories: const ['Caregiving', 'Connection'],
                  selectedCategory: null,
                  isMySessionsSelected: false,
                  onCategorySelected: (_) {},
                  onMySessionsTapped: () {},
                  today: DateTime(2026, 12, 26),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        check(find.byType(GridView).evaluate()).isNotEmpty();
        check(find.byType(SliverStickyDateGroup).evaluate()).isEmpty();

        final first = tester.getTopLeft(find.byType(SessionCard).at(0));
        final second = tester.getTopLeft(find.byType(SessionCard).at(1));
        final third = tester.getTopLeft(find.byType(SessionCard).at(2));

        // 2 columns on 768dp portrait tablet: cards 0 and 1 share row 0,
        // card 2 starts row 1 below them.
        check(second.dy).equals(first.dy);
        check(second.dx).isGreaterThan(first.dx);
        check(third.dy).isGreaterThan(first.dy);
        check(tester.takeException()).isNull();
      },
    );

    testWidgets('landscape tablet (1280x800) renders a 3-column grid', (
      tester,
    ) async {
      _setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SpacesDiscoveryView(
                sessions: _sampleSessions(),
                categories: const ['Caregiving', 'Connection'],
                selectedCategory: null,
                isMySessionsSelected: false,
                onCategorySelected: (_) {},
                onMySessionsTapped: () {},
                today: DateTime(2026, 12, 26),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final first = tester.getTopLeft(find.byType(SessionCard).at(0));
      final second = tester.getTopLeft(find.byType(SessionCard).at(1));
      final third = tester.getTopLeft(find.byType(SessionCard).at(2));
      final fourth = tester.getTopLeft(find.byType(SessionCard).at(3));

      check(second.dy).equals(first.dy);
      check(third.dy).equals(first.dy);
      check(third.dx).isGreaterThan(second.dx);
      check(fourth.dy).isGreaterThan(first.dy);
      check(tester.takeException()).isNull();
    });
  });

  group('NextSessionCard responsive layout', () {
    testWidgets('tablet landscape (1280x800) lays out image beside details', (
      tester,
    ) async {
      _setViewport(tester, const Size(1280, 800));
      final session = _sampleSessions().first;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: NextSessionCard.fromData(data: session, onTap: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final imageRect = tester.getRect(find.byType(TotemImage));
      final titleRect = tester.getRect(find.text(session.sessionTitle));

      // Side-by-side: title sits to the right of the image, overlapping it
      // vertically.
      check(titleRect.left).isGreaterOrEqual(imageRect.right);
      check(titleRect.top).isLessThan(imageRect.bottom);
      check(tester.takeException()).isNull();
    });

    testWidgets('landscape phone (844x390) stacks image above details', (
      tester,
    ) async {
      _setViewport(tester, const Size(844, 390));
      final session = _sampleSessions().first;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: NextSessionCard.fromData(data: session, onTap: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final imageRect = tester.getRect(find.byType(TotemImage));
      final titleRect = tester.getRect(find.text(session.sessionTitle));

      check(titleRect.top).isGreaterOrEqual(imageRect.bottom);
      check(tester.takeException()).isNull();
    });
  });

  group('Large text scale tolerance on tablets', () {
    testWidgets(
      'SpacesDiscoveryView does not overflow at 1.5x text scale on tablet',
      (tester) async {
        _setViewport(tester, const Size(768, 1024));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: Scaffold(
                body: SpacesDiscoveryView(
                  sessions: _sampleSessions(),
                  categories: const ['Caregiving', 'Connection'],
                  selectedCategory: null,
                  isMySessionsSelected: false,
                  onCategorySelected: (_) {},
                  onMySessionsTapped: () {},
                  today: DateTime(2026, 12, 26),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        check(tester.takeException()).isNull();
      },
    );

    testWidgets(
      'HomeView (NextSessionCard, Upcoming grid, HomeBlogCard) does not overflow at 1.5x text scale on landscape tablet',
      (tester) async {
        _setViewport(tester, const Size(1280, 800));
        final sessions = _sampleSessions();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: Scaffold(
                body: HomeView(
                  nextSession: sessions.first,
                  upcomingSessions: sessions,
                  blogPost: _sampleBlog(),
                  onSessionTap: (_) {},
                  onBlogTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        check(tester.takeException()).isNull();

        // Scroll down to build and lay out the Upcoming Sessions grid and
        // HomeBlogCard as well.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -800));
        await tester.pump();
        check(tester.takeException()).isNull();
      },
    );
  });
}
