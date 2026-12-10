import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

class SubscribedSpacesScreen extends ConsumerWidget {
  const SubscribedSpacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    final data = ref.watch(listSubscribedSpacesProvider);

    return Scaffold(
      body: SafeArea(
        child: data.when(
          data: (spaces) {
            final spacesWithSlug = spaces
                .where((space) => space.slug.value != null)
                .toList();
            if (spacesWithSlug.isEmpty) {
              return Padding(
                padding: const EdgeInsetsDirectional.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Text(
                      'Subscribed Spaces',
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const Text(
                      'You are not subscribed to any Spaces.',
                      textAlign: TextAlign.center,
                    ),
                    ElevatedButton(
                      onPressed: () {
                        TotemRouter.instance.toHome(HomeRoutes.spaces);
                      },
                      child: const Text('Browse Spaces'),
                    ),
                  ],
                ),
              );
            }
            return NestedScrollView(
              headerSliverBuilder: (context, _) {
                return [
                  SliverAppBar(
                    pinned: true,
                    expandedHeight: 150,
                    flexibleSpace: FlexibleSpaceBar(
                      title: Text(
                        'Subscribed Spaces',
                        style: theme.textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      centerTitle: true,
                    ),
                  ),
                ];
              },
              body: RefreshIndicator.adaptive(
                onRefresh: () =>
                    ref.refresh(listSubscribedSpacesProvider.future),
                child: CustomScrollView(
                  slivers: <Widget>[
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsetsDirectional.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Text(
                          'These are the Spaces you will get notifications for '
                          'when new sessions come up.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 20,
                        end: 20,
                        bottom: 20,
                      ),
                      sliver: SliverList.separated(
                        itemBuilder: (context, index) {
                          final space = spacesWithSlug[index];
                          return _SubscribedSpaceTile(
                            key: ValueKey(space.slug.value!),
                            space: space,
                          );
                        },
                        itemCount: spacesWithSlug.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          error: (error, _) => ErrorScreen(error: error),
          loading: LoadingScreen.new,
        ),
      ),
    );
  }
}

class _SubscribedSpaceTile extends ConsumerStatefulWidget {
  const _SubscribedSpaceTile({required this.space, super.key});

  final SpaceSchema space;

  @override
  ConsumerState<_SubscribedSpaceTile> createState() =>
      _SubscribedSpaceTileState();
}

class _SubscribedSpaceTileState extends ConsumerState<_SubscribedSpaceTile> {
  var _loading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () {
        final slug = widget.space.slug.value;
        if (slug != null) context.push(RouteNames.space(slug));
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(35),
        ),
        padding: const EdgeInsetsDirectional.only(
          top: 10,
          start: 20,
          bottom: 10,
          end: 15,
        ),
        child: Row(
          children: [
            Expanded(child: Text(widget.space.title)),
            GestureDetector(
              onTap: () async {
                if (_loading || widget.space.slug.value == null) return;

                setState(() {
                  _loading = true;
                });

                try {
                  final success = await ref
                      .read(spaceRepositoryProvider.notifier)
                      .unsubscribe(widget.space.slug.value!);
                  if (!success && context.mounted) {
                    await ErrorHandler.handleApiError(
                      context,
                      AppDataException('Could not confirm unsubscription'),
                    );
                  }
                } catch (error) {
                  // This is handled internally
                  // ignore: use_build_context_synchronously
                  await ErrorHandler.handleApiError(context, error);
                } finally {
                  if (mounted) {
                    setState(() {
                      _loading = false;
                    });
                  }
                }
              },
              child: Container(
                height: 35,
                width: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30),
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Center(
                  child: _loading
                      ? LoadingIndicator(
                          size: IconTheme.of(context).size ?? 24.0,
                        )
                      : TotemIcon(
                          TotemIcons.delete,
                          color: theme.colorScheme.onError,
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
