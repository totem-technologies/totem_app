import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/card_screen.dart';
import 'package:totem_core/shared/widgets/info_text.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../profile/screens/profile_image_picker.dart';
import '../widgets/referral_source_modal.dart';
import '../widgets/suggested_space_card_widget.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _pageController = PageController();

  final _formKeyTab1 = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _ageController = TextEditingController();

  Set<String> _selectedTopics = const {};
  ReferralChoices? _referralSource;
  String? _referralOther;
  bool _isLoading = false;
  bool _newsletterConsent = false;
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    _firstNameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  Future<void> _nextPage() async {
    if (_pageController.hasClients) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  void _handleTopicSelection(String slug, bool isSelected) {
    setState(() {
      _selectedTopics = Set.unmodifiable(
        {..._selectedTopics, if (isSelected) slug}
          ..removeWhere((selected) => !isSelected && selected == slug),
      );
    });
  }

  void _reconcileTopics(List<CategoryFilterSchema> categories) {
    final availableSlugs = categories.map((category) => category.slug).toSet();
    final reconciled = _selectedTopics.intersection(availableSlugs);
    if (reconciled.length != _selectedTopics.length) {
      setState(() => _selectedTopics = Set.unmodifiable(reconciled));
    }
  }

  Future<void> _submitProfile() async {
    setState(() => _isLoading = true);
    try {
      await ref
          .read(userProfileControllerProvider.notifier)
          .completeOnboarding(
            firstName: _firstNameController.text.trim(),
            referralSource: _referralSource,
            referralOther: _referralOther,
            interestTopics: _selectedTopics,
            age: int.tryParse(_ageController.text.trim()),
            newsletterConsent: _newsletterConsent,
          );
      await _nextPage();
    } catch (error, stackTrace) {
      if (mounted) {
        await ErrorHandler.handleApiError(
          context,
          error,
          stackTrace: stackTrace,
          onRetry: _submitProfile,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentPage >= 2) {
      ref.listen(listSpaceCategoriesProvider, (previous, next) {
        next.whenData(_reconcileTopics);
      });
    }
    return PopScope(
      canPop: !_isLoading,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_pageController.hasClients &&
            _pageController.page != null &&
            _pageController.page! > 0) {
          await _pageController.previousPage(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
          );
        }
      },
      child: PageView(
        controller: _pageController,
        onPageChanged: (page) => setState(() => _currentPage = page),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _GuidelinesTab(onContinue: _nextPage),
          _ProfileTab(
            formKey: _formKeyTab1,
            firstNameController: _firstNameController,
            ageController: _ageController,
            isLoading: _isLoading,
            onReferralSourceSelected: (source, other) => setState(() {
              _referralSource = source;
              _referralOther = other;
            }),
            referralSource: _referralSource,
            newsletterConsent: _newsletterConsent,
            onNewsletterConsentChanged: (consent) =>
                setState(() => _newsletterConsent = consent),
            onContinue: () async {
              FocusScope.of(context).unfocus();
              if (_formKeyTab1.currentState!.validate()) {
                setState(() => _isLoading = true);
                await _submitProfile();
                if (mounted) setState(() => _isLoading = false);
              }
            },
          ),
          _TopicsTab(
            selectedTopics: _selectedTopics,
            isLoading: _isLoading,
            isActive: _currentPage == 2,
            onTopicSelectionChanged: _handleTopicSelection,
            onContinue: _nextPage,
          ),
          _SuggestionsTab(
            selectedTopics: _selectedTopics,
            isLoading: _isLoading,
            onSeeAllSpaces: () {
              context.go(RouteNames.spaces);
            },
          ),
        ],
      ),
    );
  }
}

/// First tab: Community Guidelines acknowledgement.
class _GuidelinesTab extends StatefulWidget {
  const _GuidelinesTab({required this.onContinue});

  final VoidCallback onContinue;

  @override
  State<_GuidelinesTab> createState() => _GuidelinesTabState();
}

class _GuidelinesTabState extends State<_GuidelinesTab> {
  late final TapGestureRecognizer _communityGuidelinesRecognizer;

  @override
  void initState() {
    super.initState();
    _communityGuidelinesRecognizer = TapGestureRecognizer()
      ..onTap = () async {
        final url = AppConfig.instance.communityGuidelinesUrl;
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        }
      };
  }

  @override
  void dispose() {
    _communityGuidelinesRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CardScreen(
      children: [
        Semantics(
          header: true,
          child: Text(
            'Community Guidelines',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 24),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: theme.textTheme.bodyMedium,
            children: [
              const TextSpan(
                text:
                    'In order to keep Totem safe, we require everyone adhere to ',
              ),
              TextSpan(
                text: 'confidentiality',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(
                text:
                    '. Breaking confidentiality can be grounds for account removal.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: theme.textTheme.bodyMedium,
            children: [
              const TextSpan(
                text: 'We also encourage you to only speak about ',
              ),
              TextSpan(
                text: 'your own experience',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(
                text:
                    ", and not to share other people's information or stories.",
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: theme.textTheme.bodyMedium,
            children: [
              const TextSpan(text: 'For more details, see the full '),
              TextSpan(
                text: 'Community Guidelines',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.purple,
                  decoration: TextDecoration.underline,
                ),
                mouseCursor: SystemMouseCursors.click,
                recognizer: _communityGuidelinesRecognizer,
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: widget.onContinue,
            child: const Text('Agree and Continue'),
          ),
        ),
      ],
    );
  }
}

/// Second tab: Name, age, and referral source capture.
class _ProfileTab extends StatefulWidget {
  const _ProfileTab({
    required this.formKey,
    required this.firstNameController,
    required this.ageController,
    required this.isLoading,
    required this.onContinue,
    required this.onReferralSourceSelected,
    required this.referralSource,
    required this.newsletterConsent,
    required this.onNewsletterConsentChanged,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController firstNameController;
  final TextEditingController ageController;
  final bool isLoading;
  final VoidCallback onContinue;
  final void Function(ReferralChoices, String?) onReferralSourceSelected;
  final ReferralChoices? referralSource;
  final bool newsletterConsent;
  final ValueChanged<bool> onNewsletterConsentChanged;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab>
    with AutomaticKeepAliveClientMixin {
  String? _validateFirstName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your first name';
    }
    return null;
  }

  String? _validateAge(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your age';
    } else if (int.tryParse(value) == null) {
      return 'Please enter a valid age';
    } else if (int.parse(value) < 13) {
      return 'You must be at least 13 years old';
    }
    return null;
  }

  void _showReferralChoicesModal() async {
    final value = await showModalBottomSheet<(ReferralChoices, String?)>(
      isScrollControlled: true,
      useSafeArea: true,
      context: context,
      clipBehavior: Clip.hardEdge,
      builder: (context) =>
          ReferralSourceModal(initialSource: widget.referralSource),
    );
    if (value != null) {
      final (choice, text) = value;
      widget.onReferralSourceSelected(choice, text);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return CardScreen(
      formKey: widget.formKey,
      isLoading: widget.isLoading,
      children: [
        Semantics(
          header: true,
          child: Text(
            "Let's get to know you",
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "A few final questions and you'll be good to go.",
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Center(
          child: Stack(
            alignment: AlignmentDirectional.center,
            clipBehavior: Clip.none,
            children: [
              UserAvatar.currentUser(
                radius: 50,
                onTap: () => showProfileImagePicker(context),
              ),
              PositionedDirectional(
                bottom: -10,
                end: -10,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showProfileImagePicker(context),
                  child: Container(
                    height: 40,
                    width: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      shape: BoxShape.circle,
                    ),
                    alignment: AlignmentDirectional.center,
                    child: const TotemIcon(TotemIcons.edit),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'What do you like to be called?',
          textAlign: TextAlign.left,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: widget.firstNameController,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(hintText: 'Enter name'),
          validator: _validateFirstName,
          enabled: !widget.isLoading,
          restorationId: 'first_name_onboarding_input',
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.givenName],
          onTapOutside: (e) => FocusScope.of(context).unfocus(),
        ),
        const InfoText(
          "Other people will see this. You don't have to use your real "
          "name. Add any pronouns in parentheses if you'd like.",
        ),
        const SizedBox(height: 20),
        Text(
          'How old are you?',
          textAlign: TextAlign.left,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: widget.ageController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: 'Enter your age'),
          validator: _validateAge,
          enabled: !widget.isLoading,
          restorationId: 'age_onboarding_input',
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => widget.onContinue(),
          onTapOutside: (e) => FocusScope.of(context).unfocus(),
        ),
        const InfoText(
          'You must be over 13 to join. This is only for a legal requirement, no one '
          'will see it.',
        ),
        const SizedBox(height: 20),
        Text(
          'How did you hear about us?',
          textAlign: TextAlign.left,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _showReferralChoicesModal,
          child: Container(
            height: 53,
            padding: theme.inputDecorationTheme.contentPadding,
            decoration: BoxDecoration(
              color: const Color(0xffD9D9D9),
              borderRadius: BorderRadius.circular(20),
            ),
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              widget.referralSource?.name ?? 'Tap to select',
              maxLines: 1,
              textAlign: TextAlign.left,
              overflow: TextOverflow.ellipsis,
              style: widget.referralSource == null
                  ? theme.inputDecorationTheme.hintStyle
                  : theme.textTheme.bodyLarge,
            ),
          ),
        ),
        const InfoText(
          'This helps us understand how to reach more people like you.',
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Checkbox(
              value: widget.newsletterConsent,
              onChanged: (_) {
                widget.onNewsletterConsentChanged(!widget.newsletterConsent);
              },
            ),
            Expanded(
              child: GestureDetector(
                onTap: () {
                  widget.onNewsletterConsentChanged(!widget.newsletterConsent);
                },
                child: Text(
                  'I want to receive updates about Totem.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.start,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: widget.isLoading ? null : widget.onContinue,
          child: const Text('Continue'),
        ),
      ],
    );
  }

  @override
  bool get wantKeepAlive => true;
}

typedef _TopicSelectionChanged = void Function(String slug, bool isSelected);

/// Third tab: Topics selection.
class _TopicsTab extends ConsumerWidget {
  const _TopicsTab({
    required this.selectedTopics,
    required this.isLoading,
    required this.isActive,
    required this.onTopicSelectionChanged,
    required this.onContinue,
  });
  final Set<String> selectedTopics;
  final bool isLoading;
  final bool isActive;
  final _TopicSelectionChanged onTopicSelectionChanged;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final categories = isActive
        ? ref.watch(listSpaceCategoriesProvider)
        : const AsyncData<List<CategoryFilterSchema>>([]);
    return CardScreen(
      isLoading: isLoading,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Topics',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Pick a few. We'll help you connect with the right people.",
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        categories.when(
          data: (items) => Column(
            children: [
              for (final category in items)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: CheckboxListTile(
                    title: Text(category.name),
                    value: selectedTopics.contains(category.slug),
                    onChanged: isLoading
                        ? null
                        : (value) => onTopicSelectionChanged(
                            category.slug,
                            value ?? false,
                          ),
                    checkboxScaleFactor: 1.35,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: selectedTopics.contains(category.slug)
                            ? theme.colorScheme.primary
                            : theme.colorScheme.primaryContainer,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          error: (error, stack) => Column(
            children: [
              const InfoText("Couldn't load topics."),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: isLoading
                    ? null
                    : () => ref.invalidate(listSpaceCategoriesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
          loading: () => const Center(
            child: CircularProgressIndicator.adaptive(strokeWidth: 1.5),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: isLoading ? null : onContinue,
          child: const Text('Next'),
        ),
      ],
    );
  }
}

/// Fourth tab: Suggested spaces fetched from backend.
class _SuggestionsTab extends ConsumerWidget {
  const _SuggestionsTab({
    required this.selectedTopics,
    required this.isLoading,
    required this.onSeeAllSpaces,
  });

  final Set<String> selectedTopics;
  final bool isLoading;
  final VoidCallback onSeeAllSpaces;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final recommended = ref.watch(
      getRecommendedSessionsProvider(
        categorySlugs: CategorySlugs(selectedTopics),
        limit: 10,
      ),
    );

    return CardScreen(
      isLoading: isLoading,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Suggested sessions',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        Text(
          "We've found some sessions that might be a good fit for you.",
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        recommended.when(
          data: (sessions) {
            if (sessions.isEmpty) {
              return Column(
                children: [
                  const InfoText(
                    'No suggestions yet. Try selecting a few topics.',
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: onSeeAllSpaces,
                      child: const Text('Go to Home'),
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                for (final session in sessions) ...[
                  SuggestedSpaceCard(session: session),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onSeeAllSpaces,
                    child: const Text('See all sessions'),
                  ),
                ),
              ],
            );
          },
          error: (error, stack) {
            return Column(
              children: [
                const InfoText("Couldn't load suggestions."),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => ref.invalidate(
                      getRecommendedSessionsProvider(
                        categorySlugs: CategorySlugs(selectedTopics),
                        limit: 10,
                      ),
                    ),
                    child: const Text('Retry'),
                  ),
                ),
                OutlinedButton(
                  onPressed: onSeeAllSpaces,
                  child: const Text('See all sessions'),
                ),
              ],
            );
          },
          loading: () {
            // TODO(totem): replace with shimmer effect
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator.adaptive(strokeWidth: 1.5),
                const SizedBox(height: 12),
                Text(
                  "We're looking for sessions for you",
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onSeeAllSpaces,
                    child: const Text('See all sessions'),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
