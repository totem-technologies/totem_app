import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/spaces/screens/spaces_discovery_screen.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/models/upcoming_session_data.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/home/screens/home_view.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/empty_indicator.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/upcoming_session_card.dart';

import '../../blog/repositories/blog_repository.dart';
import 'home_loading_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(spacesSummaryProvider);
    ref.sentryReportFullyDisplayed(spacesSummaryProvider);

    final circleCount = ref.watch(
      authControllerProvider.select((auth) => auth.user?.circleCount ?? 0),
    );
    final blogPost = ref.watch(
      listBlogPostsProvider.select(
        (blogAsync) => blogAsync.maybeWhen(
          data: (page) => page.items.firstOrNull,
          orElse: () => null,
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: summary.when(
          data: (summary) {
            final nextSession = summary.upcoming
                .where((session) => !session.ended)
                .firstOrNull;
            final isNewUser = circleCount == 0 && nextSession == null;

            if (summary.explore.isEmpty && nextSession == null && !isNewUser) {
              return EmptyIndicator(
                icon: TotemIcons.home,
                onRetry: () => ref.refresh(spacesSummaryProvider.future),
              );
            }

            final upcomingSessions = UpcomingSessionData.fromSummary(
              summary,
              limit: 10,
            );

            return RefreshIndicator.adaptive(
              onRefresh: () => ref.refresh(spacesSummaryProvider.future),
              child: HomeView(
                isNewUser: isNewUser,
                nextSession: nextSession != null
                    ? UpcomingSessionData.fromSessionDetail(nextSession)
                    : null,
                upcomingSessions: upcomingSessions,
                blogPost: blogPost,
                upcomingCardBuilder: (_, data) =>
                    UpcomingSessionCard(data: data),
                onViewAllMySessions: () {
                  ref.read(mySessionsFilterProvider.notifier).mySessionFilter =
                      true;
                  TotemRouter.instance.toHome(HomeRoutes.spaces);
                },
                onViewAllUpcoming: () =>
                    TotemRouter.instance.toHome(HomeRoutes.spaces),
                onViewAllBlogs: () =>
                    TotemRouter.instance.toHome(HomeRoutes.blog),
              ),
            );
          },
          loading: () => const HomeLoadingScreen(),
          error: (error, stackTrace) {
            return ErrorScreen(
              error: error,
              showHomeButton: false,
              onRetry: () => ref.refresh(spacesSummaryProvider.future),
            );
          },
        ),
      ),
    );
  }
}
