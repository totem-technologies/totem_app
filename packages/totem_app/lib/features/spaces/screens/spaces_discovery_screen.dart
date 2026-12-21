import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/empty_indicator.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../widgets/filter.dart';
import '../widgets/session_card.dart';
import '../widgets/session_date_group.dart';
import '../widgets/sessions_header.dart';

// Filter state providers
final selectedCategoryProvider =
    NotifierProvider<_SelectedCategoryNotifier, String?>(
      _SelectedCategoryNotifier.new,
      name: 'selectedCategoryProvider',
    );

class _SelectedCategoryNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void toggle(String? category) {
    state = (state == category) ? null : category;
  }
}

final mySessionsFilterProvider =
    NotifierProvider<_MySessionsFilterNotifier, bool>(
      _MySessionsFilterNotifier.new,
      name: 'mySessionsFilterProvider',
    );

class _MySessionsFilterNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  bool get mySessionFilter => state;

  set mySessionFilter(bool enabled) => state = enabled;
}

// Memoized data providers - only recompute when dependencies change
final _allSessionsProvider = Provider<List<UpcomingSessionData>>((ref) {
  final summaryAsync = ref.watch(spacesSummaryProvider);
  return summaryAsync.maybeWhen(
    data: (summary) {
      final exploreSessions = UpcomingSessionData.fromSummary(
        summary,
        limit: null,
        includeAttendingFullSessions: true,
      );

      // Also include sessions from upcoming that aren't already in explore.
      // Both UpcomingSessionData.sessionSlug (sourced from NextSessionSchema.slug
      // via fromSpaceAndSession) and SessionDetailSchema.slug represent the same
      // session identifier, so this slug-based dedup is valid.
      final now = DateTime.now();
      final exploreSlugs = exploreSessions.map((s) => s.sessionSlug).toSet();
      final upcomingSessions = summary.upcoming
          .where(
            (s) =>
                !s.ended &&
                s.start.isAfter(now) &&
                !exploreSlugs.contains(s.slug),
          )
          .map(UpcomingSessionData.fromSessionDetail);

      return [...exploreSessions, ...upcomingSessions]
        ..sort((a, b) => a.start.compareTo(b.start));
    },
    orElse: () => [],
  );
});

final _sessionCategoriesProvider = Provider<List<String>>((ref) {
  final sessions = ref.watch(_allSessionsProvider);
  return sessions
      .map((s) => s.category)
      .whereType<String>()
      .where((c) => c.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
});

final _filteredSessionsProvider = Provider<List<UpcomingSessionData>>((ref) {
  final sessions = ref.watch(_allSessionsProvider);
  final category = ref.watch(selectedCategoryProvider);
  final onlyAttending = ref.watch(mySessionsFilterProvider);

  var filtered = sessions;

  if (onlyAttending) {
    filtered = filtered.where((s) => s.attending).toList();
  }

  if (category != null) {
    filtered = filtered.where((s) => s.category == category).toList();
  }

  return filtered;
});

List<SessionDateGroup> _groupSessions(List<UpcomingSessionData> sessions) {
  final grouped = <DateTime, List<UpcomingSessionData>>{};

  for (final session in sessions) {
    final start = session.start.toLocal();
    final dateKey = DateTime(start.year, start.month, start.day);
    grouped.putIfAbsent(dateKey, () => []).add(session);
  }

  return grouped.entries
      .map((e) => SessionDateGroup(date: e.key, sessions: e.value))
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
}

/// Threshold in pixels of scroll before the header collapses.
const _collapseScrollThreshold = 30.0;

/// Tablet grid: cards up to this width, so portrait tablets show 2 columns
/// and landscape tablets (1024px and wider) show 3.
const _tabletMaxCardWidth = 400.0;

/// Tablet card height: 160px image, 12px padding above and below the text,
/// metadata, space title, a two-line session title, the keeper row and the
/// gaps between them.
const _tabletCardHeight = 306.0;

const _tabletPortraitPadding = 24.0;
const _tabletLandscapePadding = 32.0;

class SpacesDiscoveryScreen extends ConsumerStatefulWidget {
  const SpacesDiscoveryScreen({super.key});

  @override
  ConsumerState<SpacesDiscoveryScreen> createState() =>
      _SpacesDiscoveryScreenState();
}

class _SpacesDiscoveryScreenState extends ConsumerState<SpacesDiscoveryScreen> {
  bool _isCollapsed = false;

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification) {
      final offset = notification.metrics.pixels;
      final shouldCollapse = offset > _collapseScrollThreshold;
      if (shouldCollapse != _isCollapsed) {
        setState(() => _isCollapsed = shouldCollapse);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(spacesSummaryProvider);
    final isMySessionsSelected = ref.watch(mySessionsFilterProvider);

    ref.sentryReportFullyDisplayed(spacesSummaryProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: summaryAsync.when(
          data: (_) => _buildContent(context, ref),
          loading: () => _buildLoadingState(ref, isMySessionsSelected),
          error: (err, _) => ErrorScreen(
            error: err,
            showHomeButton: false,
            onRetry: () => ref.refresh(spacesSummaryProvider.future),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    final allSessions = ref.watch(_allSessionsProvider);
    final categories = ref.watch(_sessionCategoriesProvider);
    final filteredSessions = ref.watch(_filteredSessionsProvider);
    final groupedSessions = _groupSessions(filteredSessions);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final isMySessionsSelected = ref.watch(mySessionsFilterProvider);

    if (allSessions.isEmpty) {
      return EmptyIndicator(
        icon: TotemIcons.spacesFilled,
        text: 'No sessions available yet.',
        onRetry: () => ref.refresh(spacesSummaryProvider.future),
      );
    }

    void toggleMySessions() =>
        ref.read(mySessionsFilterProvider.notifier).toggle();

    return Column(
      children: [
        // Animated header: collapses title + My Sessions button on scroll
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 250),
          sizeCurve: Curves.easeInOut,
          firstChild: SessionsHeader(
            isMySessionsSelected: isMySessionsSelected,
            onMySessionsTapped: toggleMySessions,
          ),
          secondChild: const SizedBox(width: double.infinity),
          crossFadeState: _isCollapsed
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 8, end: 16),
          child: Row(
            children: [
              Expanded(
                child: SpacesFilterBar(
                  categories: categories,
                  selectedCategory: selectedCategory,
                  onCategorySelected: (category) => ref
                      .read(selectedCategoryProvider.notifier)
                      .toggle(category),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: _isCollapsed
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 16),
                        child: MySessionsButton(
                          isSelected: isMySessionsSelected,
                          onTap: toggleMySessions,
                          iconOnly: true,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        Expanded(
          child: _ScrollFadeWrapper(
            showShadow: _isCollapsed,
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: RefreshIndicator.adaptive(
                onRefresh: () => ref.refresh(spacesSummaryProvider.future),
                child: filteredSessions.isEmpty
                    ? _buildEmptyFilterResult(
                        selectedCategory,
                        isMySessionsSelected,
                      )
                    : _buildSessionsList(
                        context,
                        groupedSessions,
                        DateTime.now(),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState(WidgetRef ref, bool isMySessionsSelected) {
    return Column(
      children: [
        SessionsHeader(
          isMySessionsSelected: isMySessionsSelected,
          onMySessionsTapped: () =>
              ref.read(mySessionsFilterProvider.notifier).toggle(),
        ),
        const Expanded(child: Center(child: LoadingIndicator())),
      ],
    );
  }

  Widget _buildEmptyFilterResult(String? category, bool isMySessionsSelected) {
    final filterName = isMySessionsSelected
        ? 'My sessions'
        : (category ?? 'All');

    final hintMessage = isMySessionsSelected
        ? "You haven't joined any sessions yet"
        : 'Try selecting a different category';

    return ListView(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 100),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isMySessionsSelected ? Icons.event_busy : Icons.filter_list,
                size: 60,
                color: Colors.grey[400],
              ),
              const SizedBox(height: 16),
              Text(
                'No sessions in "$filterName"',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Text(hintMessage, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSessionsList(
    BuildContext context,
    List<SessionDateGroup> groupedSessions,
    DateTime today,
  ) {
    final isTablet = !ViewportResolver.getViewportKind(context).isSmall;

    if (isTablet) {
      // On tablets, intentionally skip date grouping in favour of a grid.
      // The sticky date column would consume too much horizontal space at
      // wide widths. Columns follow the available width, and each card gets
      // a fixed height that fits its image and text, so cards neither
      // overflow nor leave empty space.
      final allSessions = groupedSessions.expand((g) => g.sessions).toList();
      final isLandscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      return GridView.builder(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: isLandscape
              ? _tabletLandscapePadding
              : _tabletPortraitPadding,
        ).copyWith(bottom: 20),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: _tabletMaxCardWidth,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          mainAxisExtent: _tabletCardHeight,
        ),
        itemCount: allSessions.length,
        itemBuilder: (_, index) => SessionCard(data: allSessions[index]),
      );
    }

    return CustomScrollView(
      slivers: [
        for (final group in groupedSessions)
          SliverStickyDateGroup(dateGroup: group, today: today),
        const SliverSafeArea(top: false, sliver: SliverToBoxAdapter()),
      ],
    );
  }
}

class _ScrollFadeWrapper extends StatelessWidget {
  const _ScrollFadeWrapper({required this.child, required this.showShadow});

  final Widget child;
  final bool showShadow;

  // Offset the gradient to start after the date indicator column.
  // References the single source of truth in SliverStickyDateGroup.

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        // Fade gradient that appears when scrolling, only over session cards
        PositionedDirectional(
          top: 0,
          start: SliverStickyDateGroup.dateColumnWidth,
          end: 0,
          height: 20,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity: showShadow ? 1.0 : 0.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topCenter,
                    end: AlignmentDirectional.bottomCenter,
                    colors: [
                      AppTheme.cream,
                      AppTheme.cream.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
