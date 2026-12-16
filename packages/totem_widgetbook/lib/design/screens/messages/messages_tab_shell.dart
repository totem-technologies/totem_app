import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/totem_icons.dart';

/// Catalog-only copy of the app's bottom tab bar shell
/// (BottomNavScaffold in packages/totem_app/lib/navigation/app_router.dart),
/// with the Messages tab selected. The Messages tab is shown outside
/// production only. The "join ongoing session" card above the bar only
/// appears while a session can be joined, so it is left out.
class MessagesTabShell extends StatelessWidget {
  const MessagesTabShell({required this.child, super.key});

  final Widget child;

  static const double _bottomNavHeight = 80;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      extendBody: true,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            child: NavigationBar(
              height: _bottomNavHeight,
              selectedIndex: 3,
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
