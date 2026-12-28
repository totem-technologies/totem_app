import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/features/spaces/widgets/filter.dart';
import 'package:totem_core/features/spaces/widgets/session_card.dart';
import 'package:totem_core/features/spaces/widgets/session_date_group.dart';
import 'package:totem_core/features/spaces/widgets/sessions_header.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

/// Threshold in pixels of scroll before the header collapses.
const _collapseScrollThreshold = 30.0;

/// Tablet grid: cards up to this width, so portrait tablets show 2 columns
/// and landscape tablets (1024px and wider) show 3.
const _tabletMaxCardWidth = 400.0;

/// Base tablet card height breakdown at 1.0x text scale: 160px image plus
/// 146px for padding, metadata, space title, two-line session title, keeper
/// row and gaps. The text portion scales with [MediaQuery.textScalerOf] so
/// larger system font sizes do not overflow the grid tiles.
const _tabletImageHeight = 160.0;
const _tabletTextBlockHeight = 146.0;

const _tabletPortraitPadding = 24.0;
const _tabletLandscapePadding = 32.0;

/// Groups sessions by local calendar day, sorted ascending by date.
List<SessionDateGroup> groupSessionsByDate(List<UpcomingSessionData> sessions) {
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

/// Pure data-in view for the Sessions discovery screen.
///
/// Rendered by both the production Sessions screen and Widgetbook stories.
class SpacesDiscoveryView extends StatefulWidget {
  const SpacesDiscoveryView({
    required this.sessions,
    required this.categories,
    required this.selectedCategory,
    required this.isMySessionsSelected,
    required this.onCategorySelected,
    required this.onMySessionsTapped,
    this.onRefresh,
    this.onSessionTap,
    this.imageResolver,
    this.today,
    super.key,
  });

  final List<UpcomingSessionData> sessions;
  final List<String> categories;
  final String? selectedCategory;
  final bool isMySessionsSelected;
  final ValueChanged<String?> onCategorySelected;
  final VoidCallback onMySessionsTapped;
  final Future<void> Function()? onRefresh;
  final ValueChanged<UpcomingSessionData>? onSessionTap;
  final ImageProvider? Function(String? imageUrl)? imageResolver;
  final DateTime? today;

  static double tabletCardHeightFor(BuildContext context) {
    return _tabletImageHeight +
        MediaQuery.textScalerOf(context).scale(_tabletTextBlockHeight);
  }

  @override
  State<SpacesDiscoveryView> createState() => _SpacesDiscoveryViewState();
}

class _SpacesDiscoveryViewState extends State<SpacesDiscoveryView> {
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
    final groupedSessions = groupSessionsByDate(widget.sessions);
    final listContent = widget.sessions.isEmpty
        ? _buildEmptyFilterResult(
            widget.selectedCategory,
            widget.isMySessionsSelected,
          )
        : _buildSessionsList(
            context,
            groupedSessions,
            widget.today ?? DateTime.now(),
          );

    return Column(
      children: [
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 250),
          sizeCurve: Curves.easeInOut,
          firstChild: SessionsHeader(
            isMySessionsSelected: widget.isMySessionsSelected,
            onMySessionsTapped: widget.onMySessionsTapped,
          ),
          secondChild: const SizedBox(width: double.infinity),
          crossFadeState: _isCollapsed
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(
            bottom: 8,
            end: !context.isTabletLayout
                ? 16
                : context.isTabletLandscape
                ? _tabletLandscapePadding
                : _tabletPortraitPadding,
          ),
          child: Row(
            children: [
              Expanded(
                child: SpacesFilterBar(
                  categories: widget.categories,
                  selectedCategory: widget.selectedCategory,
                  onCategorySelected: widget.onCategorySelected,
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: _isCollapsed
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 16),
                        child: MySessionsButton(
                          isSelected: widget.isMySessionsSelected,
                          onTap: widget.onMySessionsTapped,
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
              child: widget.onRefresh != null
                  ? RefreshIndicator.adaptive(
                      onRefresh: widget.onRefresh!,
                      child: listContent,
                    )
                  : listContent,
            ),
          ),
        ),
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
    if (context.isTabletLayout) {
      // On tablets, skip date grouping in favour of a responsive grid.
      // Columns follow the available width, and each tile height scales its
      // text portion with the system text scale.
      final allSessions = groupedSessions.expand((g) => g.sessions).toList();
      return GridView.builder(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.isTabletLandscape
              ? _tabletLandscapePadding
              : _tabletPortraitPadding,
        ).copyWith(bottom: 20),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: _tabletMaxCardWidth,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          mainAxisExtent: SpacesDiscoveryView.tabletCardHeightFor(context),
        ),
        itemCount: allSessions.length,
        itemBuilder: (_, index) {
          final session = allSessions[index];
          return SessionCard(
            data: session,
            image: widget.imageResolver?.call(session.imageUrl),
            onTap: widget.onSessionTap != null
                ? () => widget.onSessionTap!(session)
                : null,
          );
        },
      );
    }

    return CustomScrollView(
      slivers: [
        for (final group in groupedSessions)
          SliverStickyDateGroup(
            dateGroup: group,
            today: today,
            imageResolver: widget.imageResolver,
            onSessionTap: widget.onSessionTap,
          ),
        const SliverSafeArea(top: false, sliver: SliverToBoxAdapter()),
      ],
    );
  }
}

class _ScrollFadeWrapper extends StatelessWidget {
  const _ScrollFadeWrapper({required this.child, required this.showShadow});

  final Widget child;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        PositionedDirectional(
          top: 0,
          start: context.isTabletLayout
              ? 0
              : SliverStickyDateGroup.dateColumnWidth,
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
