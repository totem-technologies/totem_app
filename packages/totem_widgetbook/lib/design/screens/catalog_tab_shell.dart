import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Tabs of the app shell, in bottom bar order. Messages is shown outside
/// production only, as in the app.
enum CatalogTab { home, sessions, blog, messages, profile }

/// Catalog-only copy of the app's bottom tab bar shell (BottomNavScaffold in
/// packages/totem_app/lib/navigation/app_router.dart): an 80px NavigationBar
/// with rounded top corners, and the ongoing-session card above it while a
/// session can be joined.
class CatalogTabShell extends StatelessWidget {
  const CatalogTabShell({
    required this.child,
    required this.selectedTab,
    this.ongoingSessionTitle,
    super.key,
  });

  final Widget child;
  final CatalogTab selectedTab;

  /// Title shown on the ongoing-session card. Null hides the card.
  final String? ongoingSessionTitle;

  static const double bottomNavHeight = 80;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      extendBody: true,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SafeArea(
            bottom: false,
            child: ongoingSessionTitle == null
                ? const SizedBox.shrink()
                : CatalogOngoingSessionCard(title: ongoingSessionTitle!),
          ),
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            child: NavigationBar(
              height: bottomNavHeight,
              selectedIndex: selectedTab.index,
              destinations: const [
                NavigationDestination(
                  icon: TotemIcon(TotemIcons.home),
                  selectedIcon: TotemIcon(
                    TotemIcons.homeFilled,
                    fillColor: false,
                  ),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: TotemIcon(TotemIcons.spaces),
                  selectedIcon: TotemIcon(
                    TotemIcons.spacesFilled,
                    fillColor: false,
                  ),
                  label: 'Sessions',
                ),
                NavigationDestination(
                  icon: TotemIcon(TotemIcons.blog),
                  selectedIcon: TotemIcon(
                    TotemIcons.blogFilled,
                    fillColor: false,
                  ),
                  label: 'Blog',
                ),
                NavigationDestination(
                  icon: TotemIcon(TotemIcons.messages),
                  selectedIcon: TotemIcon(
                    TotemIcons.messagesFilled,
                    fillColor: false,
                  ),
                  label: 'Messages',
                ),
                NavigationDestination(
                  icon: TotemIcon(TotemIcons.profile),
                  selectedIcon: TotemIcon(
                    TotemIcons.profileFilled,
                    fillColor: false,
                  ),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Catalog-only copy of JoinOngoingSessionCard
/// (packages/totem_app/lib/features/home/widgets/join_ongoing_session_card.dart).
class CatalogOngoingSessionCard extends StatelessWidget {
  const CatalogOngoingSessionCard({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsetsDirectional.only(start: 20, end: 20, bottom: 10),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(10),
        child: Row(
          spacing: 10,
          children: [
            const UserAvatar.custom(radius: 24, seed: 'ongoing-keeper'),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ongoing session',
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: const Size.square(46),
              ),
              child: const Text('Join now'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Local catalog photo, cropped like TotemImage (BoxFit.cover). Bundled
/// assets keep the stories offline.
class CatalogPhoto extends StatelessWidget {
  const CatalogPhoto(this.asset, {super.key});

  final String asset;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) =>
          const ColoredBox(color: AppTheme.cream),
    );
  }
}
