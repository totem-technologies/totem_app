import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/spaces/screens/spaces_discovery_view.dart';
import 'package:totem_core/features/spaces/widgets/sessions_header.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/empty_indicator.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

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

class SpacesDiscoveryScreen extends ConsumerWidget {
  const SpacesDiscoveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(spacesSummaryProvider);
    final isMySessionsSelected = ref.watch(mySessionsFilterProvider);

    ref.sentryReportFullyDisplayed(spacesSummaryProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: summaryAsync.when(
          data: (_) => _buildContent(context, ref),
          loading: () => Column(
            children: [
              SessionsHeader(
                isMySessionsSelected: isMySessionsSelected,
                onMySessionsTapped: () =>
                    ref.read(mySessionsFilterProvider.notifier).toggle(),
              ),
              const Expanded(child: Center(child: LoadingIndicator())),
            ],
          ),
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
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final isMySessionsSelected = ref.watch(mySessionsFilterProvider);

    if (allSessions.isEmpty) {
      return EmptyIndicator(
        icon: TotemIcons.spacesFilled,
        text: 'No sessions available yet.',
        onRetry: () => ref.refresh(spacesSummaryProvider.future),
      );
    }

    return SpacesDiscoveryView(
      sessions: filteredSessions,
      categories: categories,
      selectedCategory: selectedCategory,
      isMySessionsSelected: isMySessionsSelected,
      onCategorySelected: (category) =>
          ref.read(selectedCategoryProvider.notifier).toggle(category),
      onMySessionsTapped: () =>
          ref.read(mySessionsFilterProvider.notifier).toggle(),
      onRefresh: () => ref.refresh(spacesSummaryProvider.future),
    );
  }
}
