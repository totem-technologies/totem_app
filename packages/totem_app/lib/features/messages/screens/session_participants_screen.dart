import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

/// Keeper-only screen showing a session's registered participants.
class SessionParticipantsScreen extends ConsumerStatefulWidget {
  const SessionParticipantsScreen({required this.session, super.key});

  final SessionDetailSchema session;

  @override
  ConsumerState<SessionParticipantsScreen> createState() =>
      _SessionParticipantsScreenState();
}

class _SessionParticipantsScreenState
    extends ConsumerState<SessionParticipantsScreen> {
  static const _pageSize = 50;

  late Future<PagedSessionParticipantSchema> _participants;
  final _items = <SessionParticipantSchema>[];
  int _count = 0;
  int _offset = 0;
  bool _loadingMore = false;
  bool _opening = false;
  Object _requestOwner = Object();
  String? _accountSlug;

  @override
  void initState() {
    super.initState();
    _accountSlug = ref.read(authControllerProvider).user?.slug.value;
    _participants = _loadFirstPage();
  }

  Future<PagedSessionParticipantSchema> _loadFirstPage() async {
    final requestOwner = _requestOwner = Object();
    final page = await ref
        .read(messagesRepositoryProvider)
        .getSessionParticipants(widget.session.slug, limit: _pageSize);
    if (mounted && identical(requestOwner, _requestOwner)) {
      _items
        ..clear()
        ..addAll(page.items);
      _count = page.count;
      _offset = page.items.length;
    }
    return page;
  }

  @override
  void didUpdateWidget(covariant SessionParticipantsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.slug != widget.session.slug) {
      _items.clear();
      _count = 0;
      _offset = 0;
      _participants = _loadFirstPage();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _offset >= _count) return;
    setState(() => _loadingMore = true);
    final requestOwner = _requestOwner;
    try {
      final page = await ref
          .read(messagesRepositoryProvider)
          .getSessionParticipants(
            widget.session.slug,
            limit: _pageSize,
            offset: _offset,
          );
      if (!mounted || !identical(requestOwner, _requestOwner)) return;
      setState(() {
        _items.addAll(page.items);
        _offset += page.items.length;
        _count = page.count;
      });
    } catch (_) {
      if (mounted && identical(requestOwner, _requestOwner)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load more participants.')),
        );
      }
    } finally {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _openConversation(String slug) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final summary = await ref
          .read(messagesRepositoryProvider)
          .openConversation(slug);
      if (!mounted) return;
      context.push(RouteNames.messageThread(summary.id), extra: summary);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open conversation.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      final accountSlug = next.user?.slug.value;
      if (_accountSlug != accountSlug) {
        _accountSlug = accountSlug;
        setState(() {
          _items.clear();
          _count = 0;
          _offset = 0;
          _participants = _loadFirstPage();
        });
      }
    });
    final theme = Theme.of(context);
    final session = widget.session;
    final date = DateFormat(
      'EEEE, MMM d · h:mm a',
    ).format(session.start.toLocal());

    return Scaffold(
      backgroundColor: AppTheme.surfaceCard,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _NavBar(),
          const Divider(height: 1, thickness: 1, color: AppTheme.divider),
          Container(
            width: double.infinity,
            color: AppTheme.surfaceCard,
            padding: const EdgeInsetsDirectional.fromSTEB(20, 28, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Container(
                      width: 4,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppTheme.messagePurple,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        session.title,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppTheme.textHeading,
                          fontWeight: FontWeight.w600,
                          fontSize: 28,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  date,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textMuted,
                    height: 1.5,
                  ),
                ),
                Text(
                  '$_count participants  ·  ${session.duration} min',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textMuted,
                    height: 1.5,
                  ),
                ),
                if (session.canMessageParticipantsOrDefault)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ElevatedButton(
                      onPressed: () => context.push(
                        RouteNames.composeToParticipants(session.slug),
                        extra: session,
                      ),
                      child: const Text('Message participants'),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppTheme.divider),
          Expanded(
            child: FutureBuilder<PagedSessionParticipantSchema>(
              future: _participants,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load participants.'),
                        TextButton(
                          onPressed: () => setState(() {
                            _participants = _loadFirstPage();
                          }),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 32),
                  children: [
                    _SectionLabel('PARTICIPANTS · $_count'),
                    const SizedBox(height: 12),
                    if (_items.isEmpty)
                      const Center(child: Text('No participants found.')),
                    for (var i = 0; i < _items.length; i++) ...[
                      _ParticipantCard(
                        participant: _items[i],
                        color: AppTheme
                            .avatarPalette[i % AppTheme.avatarPalette.length],
                        enabled: !_opening && _items[i].slug != null,
                        onTap: _items[i].slug == null
                            ? null
                            : () => _openConversation(_items[i].slug!),
                      ),
                      if (i != _items.length - 1) const SizedBox(height: 10),
                    ],
                    if (_offset < _count)
                      Center(
                        child: TextButton(
                          onPressed: _loadingMore ? null : _loadMore,
                          child: _loadingMore
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Load more'),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: AppTheme.surfaceCard,
        height: 52,
        padding: const EdgeInsetsDirectional.only(start: 12, end: 20),
        child: Row(
          children: [
            IconButton(
              onPressed: () => context.pop(),
              icon: const TotemIcon(
                TotemIcons.arrowBack,
                size: 18,
                color: AppTheme.textHeading,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'session',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppTheme.textHeading,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: AppTheme.textMuted,
      fontSize: 10,
      fontWeight: FontWeight.w500,
      letterSpacing: 1.2,
    ),
  );
}

class _ParticipantCard extends StatelessWidget {
  const _ParticipantCard({
    required this.participant,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final SessionParticipantSchema participant;
  final Color color;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surfaceCard,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        height: 76,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Row(
          children: [
            UserAvatar.custom(
              seed:
                  participant.profileAvatarSeed ??
                  participant.slug ??
                  participant.name,
              radius: 22,
              borderWidth: 0,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                participant.name,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppTheme.textHeading,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              enabled ? Icons.chevron_right : Icons.chat_bubble_outline,
              color: enabled ? AppTheme.chevron : AppTheme.textMuted,
              size: 22,
            ),
          ],
        ),
      ),
    ),
  );
}
