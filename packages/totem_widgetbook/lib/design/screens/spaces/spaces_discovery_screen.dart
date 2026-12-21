import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/date.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

import '../catalog_sessions_data.dart';
import '../catalog_tab_shell.dart';

class _SessionDateGroup {
  const _SessionDateGroup({required this.date, required this.sessions});

  final DateTime date;
  final List<CatalogSession> sessions;
}

List<_SessionDateGroup> _groupSessions(List<CatalogSession> sessions) {
  final grouped = <DateTime, List<CatalogSession>>{};

  for (final session in sessions) {
    final start = session.start.toLocal();
    final dateKey = DateTime(start.year, start.month, start.day);
    grouped.putIfAbsent(dateKey, () => []).add(session);
  }

  return grouped.entries
      .map((e) => _SessionDateGroup(date: e.key, sessions: e.value))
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

/// Catalog-only copy of the production Sessions discovery screen
/// (packages/totem_app/lib/features/spaces/screens/spaces_discovery_screen.dart),
/// kept 1:1 with production. Tablets (by ViewportResolver) use a grid whose
/// columns follow the available width and whose cards have a fixed height.
class ProductionSpacesDiscoveryScreen extends StatefulWidget {
  const ProductionSpacesDiscoveryScreen({
    required this.sessions,
    this.categories = catalogCategories,
    super.key,
  });

  final List<CatalogSession> sessions;
  final List<String> categories;

  @override
  State<ProductionSpacesDiscoveryScreen> createState() =>
      _ProductionSpacesDiscoveryScreenState();
}

class _ProductionSpacesDiscoveryScreenState
    extends State<ProductionSpacesDiscoveryScreen> {
  bool _isCollapsed = false;
  bool _mySessions = false;
  String? _category;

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
    return Scaffold(
      body: SafeArea(bottom: false, child: _buildContent(context)),
    );
  }

  Widget _buildContent(BuildContext context) {
    final allSessions = widget.sessions;
    var filteredSessions = allSessions;
    if (_mySessions) {
      filteredSessions = filteredSessions.where((s) => s.attending).toList();
    }
    if (_category case final category?) {
      filteredSessions = filteredSessions
          .where((s) => s.category == category)
          .toList();
    }
    final groupedSessions = _groupSessions(filteredSessions);

    void toggleMySessions() => setState(() => _mySessions = !_mySessions);

    return Column(
      children: [
        // Animated header: collapses title + My Sessions button on scroll
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 250),
          sizeCurve: Curves.easeInOut,
          firstChild: _SessionsHeader(
            isMySessionsSelected: _mySessions,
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
                child: _SpacesFilterBar(
                  categories: widget.categories,
                  selectedCategory: _category,
                  onCategorySelected: (category) => setState(
                    () => _category = _category == category ? null : category,
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: _isCollapsed
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(start: 16),
                        child: _MySessionsButton(
                          isSelected: _mySessions,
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
              child: filteredSessions.isEmpty
                  ? _buildEmptyFilterResult(_category, _mySessions)
                  : _buildSessionsList(
                      context,
                      groupedSessions,
                      DateTime.now(),
                    ),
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
    List<_SessionDateGroup> groupedSessions,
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
        itemBuilder: (_, index) =>
            ProductionSessionCard(data: allSessions[index]),
      );
    }

    return CustomScrollView(
      slivers: [
        for (final group in groupedSessions)
          _SliverStickyDateGroup(dateGroup: group, today: today),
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
        // Fade gradient that appears when scrolling, only over session cards
        PositionedDirectional(
          top: 0,
          start: _SliverStickyDateGroup.dateColumnWidth,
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

/// Copy of SessionsHeader / MySessionsButton
/// (packages/totem_app/lib/features/spaces/widgets/sessions_header.dart).
class _SessionsHeader extends StatelessWidget {
  const _SessionsHeader({
    required this.onMySessionsTapped,
    this.isMySessionsSelected = false,
  });

  final VoidCallback onMySessionsTapped;
  final bool isMySessionsSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.all(20).copyWith(bottom: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Sessions',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          _MySessionsButton(
            isSelected: isMySessionsSelected,
            onTap: onMySessionsTapped,
          ),
        ],
      ),
    );
  }
}

class _MySessionsButton extends StatelessWidget {
  const _MySessionsButton({
    required this.isSelected,
    required this.onTap,
    this.iconOnly = false,
  });

  final bool isSelected;
  final VoidCallback onTap;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final contentColor = isSelected ? Colors.white : primaryColor;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          color: isSelected ? primaryColor : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: iconOnly ? 10 : 16,
          vertical: 10,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TotemIcon(TotemIcons.mySessions, size: 16, color: contentColor),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              child: iconOnly
                  ? const SizedBox.shrink()
                  : Row(
                      children: [
                        const SizedBox(width: 8),
                        Text(
                          'My Sessions',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: contentColor,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Copy of SpacesFilterBar
/// (packages/totem_app/lib/features/spaces/widgets/filter.dart).
class _SpacesFilterBar extends StatelessWidget {
  const _SpacesFilterBar({
    required this.categories,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  final List<String> categories;
  final String? selectedCategory;
  final ValueChanged<String?> onCategorySelected;

  /// Matches the list padding: 16 on phones, 24 on portrait tablets and
  /// 32 on landscape tablets.
  static double _startMargin(BuildContext context) {
    if (ViewportResolver.getViewportKind(context).isSmall) return 16;
    return MediaQuery.orientationOf(context) == Orientation.landscape ? 32 : 24;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      constraints: const BoxConstraints(maxWidth: 500),
      margin: EdgeInsetsDirectional.only(
        top: 8,
        bottom: 8,
        start: _startMargin(context),
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
        borderRadius: BorderRadius.circular(50),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(50),
        child: Stack(
          children: [
            Material(
              type: MaterialType.transparency,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                children: [
                  _SpacesFilterChip(
                    label: 'All',
                    isSelected: selectedCategory == null,
                    onTap: () => onCategorySelected(null),
                  ),
                  ...categories.map(
                    (category) => _SpacesFilterChip(
                      label: category,
                      isSelected: category == selectedCategory,
                      onTap: () => onCategorySelected(category),
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Container(
                width: 28,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(50),
                    bottomRight: Radius.circular(50),
                  ),
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerEnd,
                    end: AlignmentDirectional.centerStart,
                    stops: const [0, 0.2, 1],
                    colors: [
                      Colors.white,
                      Colors.white,
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 16,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(50),
                    bottomLeft: Radius.circular(50),
                  ),
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    stops: const [0.5, 1],
                    colors: [Colors.white, Colors.white.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpacesFilterChip extends StatelessWidget {
  const _SpacesFilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Center(
        child: GestureDetector(
          onTap: () async {
            onTap();
            await Scrollable.ensureVisible(
              context,
              duration: const Duration(milliseconds: 300),
              alignment: 0.5,
            );
          },
          child: Chip(
            label: Text(label),
            backgroundColor: isSelected
                ? theme.colorScheme.primary
                : Colors.transparent,
            labelStyle: TextStyle(
              color: isSelected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
            ),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          ),
        ),
      ),
    );
  }
}

/// Copy of SliverStickyDateGroup
/// (packages/totem_app/lib/features/spaces/widgets/session_date_group.dart).
class _SliverStickyDateGroup extends StatelessWidget {
  const _SliverStickyDateGroup({required this.dateGroup, required this.today});

  final _SessionDateGroup dateGroup;
  final DateTime today;

  static const double dateColumnWidth =
      _DateIndicator._width + 16 + 12; // left pad + width + gap

  @override
  Widget build(BuildContext context) {
    final isToday = DateUtils.isSameDay(dateGroup.date, today);

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsetsDirectional.only(bottom: 16),
          sliver: SliverCrossAxisGroup(
            slivers: [
              SliverConstrainedCrossAxis(
                maxExtent: dateColumnWidth,
                sliver: SliverPersistentHeader(
                  pinned: true,
                  delegate: _DateIndicatorHeaderDelegate(
                    date: dateGroup.date,
                    isToday: isToday,
                    scaler: MediaQuery.textScalerOf(context),
                  ),
                ),
              ),
              SliverCrossAxisExpanded(
                flex: 1,
                sliver: SliverPadding(
                  padding: const EdgeInsetsDirectional.only(end: 16),
                  sliver: SliverList.separated(
                    itemCount: dateGroup.sessions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (_, index) =>
                        ProductionSessionCard(data: dateGroup.sessions[index]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DateIndicatorHeaderDelegate extends SliverPersistentHeaderDelegate {
  _DateIndicatorHeaderDelegate({
    required this.date,
    required this.isToday,
    required this.scaler,
  });

  final DateTime date;
  final bool isToday;
  final TextScaler scaler;

  @override
  double get minExtent => scaler.scale(_DateIndicator._height);

  @override
  double get maxExtent => scaler.scale(_DateIndicator._height);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: _DateIndicator(date: date, isToday: isToday),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _DateIndicatorHeaderDelegate oldDelegate) {
    return date != oldDelegate.date ||
        isToday != oldDelegate.isToday ||
        scaler != oldDelegate.scaler;
  }
}

class _DateIndicator extends StatelessWidget {
  const _DateIndicator({required this.date, required this.isToday});

  final DateTime date;
  final bool isToday;

  static const _width = 50.0;
  static const _height = 70.0;
  static const _borderRadius = 10.0;

  @override
  Widget build(BuildContext context) {
    final dayNumber = date.day.toString();
    final dayOfWeek = DateFormat('E').format(date);
    final monthName = DateFormat('MMM').format(date);

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: _width,
        maxWidth: _width,
        minHeight: _height,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_borderRadius),
        ),
        child: isToday
            ? _buildTodayContent(dayNumber, dayOfWeek)
            : _buildDateContent(dayNumber, dayOfWeek, monthName),
      ),
    );
  }

  Widget _buildTodayContent(String dayNumber, String dayOfWeek) {
    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.symmetric(vertical: 5),
            decoration: const BoxDecoration(
              color: AppTheme.mauve,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(_borderRadius),
              ),
            ),
            child: Text(
              '${dayNumber} ${dayOfWeek.toUpperCase()}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const Expanded(
          flex: 2,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Today',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.gray,
                ),
                maxLines: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateContent(
    String dayNumber,
    String dayOfWeek,
    String monthName,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.gray.withValues(alpha: 0.3),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(_borderRadius),
            ),
          ),
          child: Text(
            monthName.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppTheme.deepGray,
            ),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dayNumber,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.gray,
                    height: 1.2,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dayOfWeek.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.gray,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Copy of SessionCard
/// (packages/totem_app/lib/features/spaces/widgets/session_card.dart).
/// The image is capped at 160px, so in the fixed-ratio tablet grid the card
/// leaves empty space under its content.
class ProductionSessionCard extends StatelessWidget {
  const ProductionSessionCard({required this.data, super.key});

  final CatalogSession data;

  static const _borderRadius = 16.0;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {},
          borderRadius: BorderRadius.circular(_borderRadius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: CatalogPhoto(data.photo),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _metadata(),
                    const SizedBox(height: 8),
                    Text(
                      data.spaceTitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AppTheme.slate.withValues(alpha: 0.6),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      data.sessionTitle,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.slate,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        UserAvatar.custom(
                          radius: 14,
                          borderWidth: 0,
                          seed: data.keeperName,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'with ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.slate.withValues(alpha: 0.7),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            data.keeperName,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.slate,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metadata() {
    final textStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppTheme.slate.withValues(alpha: 0.8),
    );
    final iconColor = AppTheme.slate.withValues(alpha: 0.7);

    final availabilityText = data.attending
        ? 'Attending'
        : data.seatsLeft == 0
        ? 'Full'
        : '${data.seatsLeft} seats left';

    return Row(
      children: [
        TotemIcon(TotemIcons.clockCircle, size: 14, color: iconColor),
        const SizedBox(width: 4),
        Text(
          '${formatTimeOnly(data.start)} ${formatTimePeriod(data.start)}',
          style: textStyle,
        ),
        const SizedBox(width: 16),
        if (data.attending)
          TotemIcon(TotemIcons.checkmark, size: 14, color: iconColor)
        else
          TotemIcon(TotemIcons.seats, size: 14, color: iconColor),
        const SizedBox(width: 4),
        Text(availabilityText, style: textStyle),
      ],
    );
  }
}
