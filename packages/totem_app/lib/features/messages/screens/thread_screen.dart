import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:go_router/go_router.dart';

import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/config/theme.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/keeper/repositories/keeper_repository.dart';
import 'package:totem_core/features/sessions/screens/keeper_profile_sheet.dart';
import 'package:totem_core/features/sessions/widgets/participant_info_modal.dart';

import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';
import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';

class ThreadScreen extends ConsumerStatefulWidget {
  const ThreadScreen({
    super.key,
    required this.conversationId,
    this.sessionSlug,
  });

  final String conversationId;
  final String? sessionSlug;

  @override
  ConsumerState<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends ConsumerState<ThreadScreen> {
  MessageSync? _messageSync;
  final _draftController = TextEditingController();
  String? _loadedAccount;
  bool _openingPeerProfile = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reportVisibility();
  }

  @override
  void didUpdateWidget(covariant ThreadScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _draftController.clear();
      _reportVisibility();
    }
  }

  @override
  void dispose() {
    _messageSync?.clearVisibleConversation(widget.conversationId);
    _draftController.dispose();
    super.dispose();
  }

  String? get _accountSlug {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated
        ? auth.user?.slug.value
        : null;
  }

  bool _canPresentPeerProfile(String? account, String conversationId) =>
      mounted &&
      account != null &&
      _accountSlug == account &&
      widget.conversationId == conversationId &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _openPeerProfile(
    String slug,
    String? account,
    String conversationId, {
    bool retry = false,
  }) async {
    if (_openingPeerProfile ||
        !_canPresentPeerProfile(account, conversationId)) {
      return;
    }
    _openingPeerProfile = true;
    final profileProvider = keeperProfileProvider(slug);
    if (retry) ref.invalidate(profileProvider);
    final subscription = ref.listenManual(profileProvider, (_, _) {});
    try {
      Object? profileError;
      try {
        await ref.read(profileProvider.future);
      } catch (error) {
        profileError = error;
      }
      if (!mounted || !_canPresentPeerProfile(account, conversationId)) return;
      if (profileError is AppException &&
              profileError.code == 'HTTP_ERROR_404' ||
          profileError is ApiError<dynamic, dynamic> &&
              profileError.statusCode == 404) {
        showParticipantInfoModal(context, slug);
        return;
      }
      if (profileError != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Could not load profile.'),
              action: SnackBarAction(
                label: 'Retry',
                onPressed: () => _openPeerProfile(
                  slug,
                  account,
                  conversationId,
                  retry: true,
                ),
              ),
            ),
          );
        return;
      }
      await showKeeperProfileSheet(context, slug);
    } finally {
      subscription.close();
      _openingPeerProfile = false;
    }
  }

  void _reportVisibility() {
    final conversationId = widget.conversationId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.conversationId != conversationId) return;
      final messageSync = ref.read(messageSyncProvider.notifier);
      _messageSync = messageSync;
      if (ModalRoute.of(context)?.isCurrent == true) {
        messageSync.setVisibleConversation(conversationId);
      } else {
        messageSync.clearVisibleConversation(conversationId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = authControllerProvider.select(
      (value) => value.status == AuthStatus.authenticated
          ? value.user?.slug.value
          : null,
    );
    ref.listen(accountProvider, (previous, next) {
      if (previous != next) _draftController.clear();
    });
    final account = ref.watch(accountProvider);
    final watchedConversation = ref.watch(
      messageConversationProvider(widget.conversationId),
    );
    final conversation = _loadedAccount != account
        ? watchedConversation.unwrapPrevious()
        : watchedConversation;
    return conversation.when(
      skipLoadingOnReload: true,
      loading: () {
        final previous = conversation.value;
        if (previous != null && _loadedAccount == account && account != null) {
          return _conversationScreen(previous, account);
        }
        if (account != null) {
          return _conversationScreen(null, account);
        }
        return const Scaffold(
          backgroundColor: AppTheme.cream,
          body: Center(child: CircularProgressIndicator()),
        );
      },
      error: (error, stackTrace) {
        final previous = conversation.value;
        if (error is AppNetworkException &&
            previous != null &&
            _loadedAccount == account &&
            account != null) {
          return _conversationScreen(previous, account);
        }
        return Scaffold(
          backgroundColor: AppTheme.cream,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load conversation.'),
                TextButton(
                  onPressed: () => ref.invalidate(
                    messageConversationProvider(widget.conversationId),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      },
      data: (conversation) {
        _loadedAccount = account;
        return _conversationScreen(conversation, account);
      },
    );
  }

  Widget _conversationScreen(
    ConversationSummarySchema? conversation,
    String? account,
  ) => Scaffold(
    backgroundColor: AppTheme.cream,
    body: Column(
      children: [
        _ThreadHeader(
          conversation: conversation,
          showOverflow: widget.sessionSlug != null,
          onPeerTap: (slug) =>
              _openPeerProfile(slug, account, widget.conversationId),
        ),
        Expanded(
          child: PrivateThreadContent(
            conversationId: widget.conversationId,
            canSend: conversation?.canSend ?? false,
            sessionSlug: widget.sessionSlug,
            draftController: _draftController,
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 20),
            itemSpacing: 19,
          ),
        ),
      ],
    ),
  );
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({
    required this.conversation,
    required this.showOverflow,
    required this.onPeerTap,
  });

  final ConversationSummarySchema? conversation;
  final bool showOverflow;
  final ValueChanged<String> onPeerTap;

  @override
  Widget build(BuildContext context) {
    final peer = conversation?.peer;
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      color: AppTheme.surfaceCard,
      padding: EdgeInsetsDirectional.only(top: topPadding),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => context.pop(),
                child: const TotemIcon(
                  TotemIcons.arrowBack,
                  size: 18,
                  color: AppTheme.textHeading,
                ),
              ),
              const SizedBox(width: 10),
              if (peer != null) ...[
                if (peer.slug case final slug?)
                  Semantics(
                    button: true,
                    label: 'View ${peer.name} profile',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => onPeerTap(slug),
                      child: UserAvatar.custom(
                        seed: peer.profileAvatarSeed,
                        radius: 23,
                        borderWidth: 0,
                      ),
                    ),
                  )
                else
                  UserAvatar.custom(
                    seed: peer.profileAvatarSeed,
                    radius: 23,
                    borderWidth: 0,
                  ),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    peer.name,
                    style: const TextStyle(
                      color: AppTheme.textHeading,
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (showOverflow)
                const Text(
                  '⋮',
                  style: TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
