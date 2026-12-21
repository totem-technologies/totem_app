import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/widgets/space_card.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

class HomeLoadingScreen extends StatelessWidget {
  const HomeLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: SpaceCard.shimmer(),
        ),
        SizedBox(
          height: 180,
          child: ListView.separated(
            itemCount: 3,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.all(16),
            itemBuilder: (context, index) {
              return SpaceCard.shimmer(compact: true);
            },
            separatorBuilder: (context, index) => const SizedBox(width: 16),
          ),
        ),
        GridView.builder(
          padding: const EdgeInsetsDirectional.all(16),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: ViewportResolver.getViewportKind(context).isSmall
                ? 1
                : 2,
            childAspectRatio: 16 / 21,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemBuilder: (context, index) {
            return SpaceCard.shimmer(compact: true);
          },
          itemCount: 6,
          shrinkWrap: true,
        ),
      ],
    );
  }
}
