import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/widgets/background.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';

/// Catalog participants for the keeper panels.
const catalogParticipantNames = [
  'Daisy Mccoy',
  'Amara Okafor',
  'Leo Fischer',
  'Priya Raman',
  'Tomás Ortega',
  'Hana Sato',
  'Noah Williams',
  'Zoe Martin',
];

/// The catalog slug of the participant at [index].
String catalogParticipantSlug(int index) => 'participant-${index + 1}';

/// A profile override so avatars and names resolve without the API.
Override catalogUserProfiles() => userProfileProvider.overrideWith((ref, slug) {
  final index = int.tryParse(slug.split('-').last);
  final name = index == null || index < 1
      ? slug
      : catalogParticipantNames[(index - 1) % catalogParticipantNames.length];
  // Synchronous so the first frame already shows names.
  return SynchronousFuture(
    PublicUserSchema(
      slug: Omittable(slug),
      name: Omittable(name),
      profileAvatarType: ProfileAvatarTypeEnum.td,
      profileAvatarSeed: slug,
      dateCreated: DateTime.utc(2024, 3),
      circleCount: const Omittable(12),
    ),
  );
});

/// Hosts a keeper panel the way the live room presents it.
///
/// By default it is the production [DockedSessionSidePanel]: a full-height
/// card on the right over the room. With [sheet] it is the phone bottom
/// sheet instead.
class SessionPanelFrame extends StatelessWidget {
  const SessionPanelFrame({
    required this.child,
    this.sheet = false,
    this.overrides = const [],
    super.key,
  });

  final Widget child;
  final bool sheet;
  final List<Override> overrides;

  @override
  Widget build(BuildContext context) {
    final panel = sheet
        ? Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.heightOf(context) * 0.9,
              ),
              child: Material(
                color: AppTheme.cream,
                clipBehavior: Clip.antiAlias,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: child,
              ),
            ),
          )
        : DockedSessionSidePanel(open: true, child: child);
    return ProviderScope(
      overrides: overrides,
      child: RoomBackground(
        status: RoomStatus.active,
        child: SizedBox.expand(
          child: Stack(
            children: [
              if (sheet)
                const Positioned.fill(child: ColoredBox(color: Colors.black26)),
              panel,
            ],
          ),
        ),
      ),
    );
  }
}
