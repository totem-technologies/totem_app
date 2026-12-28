import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Shows participant information in a responsive modal.
void showParticipantInfoModal(BuildContext context, String participant) {
  showResponsiveModal<void>(
    context: sessionNavigatorContext(context),
    useRootNavigator: false,
    showDragHandle: true,
    bottomSheetBuilder: (context) => Row(
      children: [
        Expanded(child: ParticipantInfoWidget(participant: participant)),
      ],
    ),
    largeScreenBuilder: (context) =>
        ParticipantInfoWidget(participant: participant),
  );
}

/// Displays the profile information for a participant identity.
class ParticipantInfoWidget extends ConsumerWidget {
  const ParticipantInfoWidget({required this.participant, super.key});

  final String participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(userProfileProvider(participant));
    return DefaultTextStyle.merge(
      style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.slate),
      child: IntrinsicWidth(
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16.0),
            child: profile.when(
              data: (user) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: UserAvatar.fromUserSchema(
                      user,
                      radius: 42,
                      borderWidth: 0,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user.name.value ?? user.slug.value ?? 'Participant',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.slate,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${user.circleCount.value ?? 0}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate,
                    ),
                  ),
                  const Text(
                    'Sessions joined',
                    style: TextStyle(color: AppTheme.slate),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    DateFormat('MMM, yyyy').format(user.dateCreated),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate,
                    ),
                  ),
                  const Text(
                    'Member Since',
                    style: TextStyle(color: AppTheme.slate),
                  ),
                ],
              ),
              error: (error, stackTrace) =>
                  const Text('Error loading user info'),
              loading: () => const LoadingIndicator(),
            ),
          ),
        ),
      ),
    );
  }
}
