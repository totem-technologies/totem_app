// Catalog-only copy of the main-tab Messages UI from
// packages/totem_app/lib/features/messages/widgets/message_search_field.dart.
// Keep it in sync with the app; navigation calls are removed.
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';

class MessageSearchField extends StatelessWidget {
  const MessageSearchField({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: AppTheme.messageSearchBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Text(
        'Search messages',
        style: TextStyle(
          color: AppTheme.messageSearchText,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
