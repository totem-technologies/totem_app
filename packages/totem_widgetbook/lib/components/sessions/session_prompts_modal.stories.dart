import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_prompts_modal.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'session_prompts_modal.stories.g.dart';

/// Keeper panel: More options › Manage Prompts.
const meta = Meta(SessionPromptsModal.new, argsType: SessionPromptsInput.new);

const component = ComponentMeta(path: 'Components/Sessions');

const _sessionSlug = 'catalog-session';

enum SessionPromptsVariant { prompts, empty, loading }

class SessionPromptsInput {
  const SessionPromptsInput({
    this.variant = SessionPromptsVariant.prompts,
    this.sheet = false,
  });

  final SessionPromptsVariant variant;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;
}

const _prompts = [
  SessionPromptSchema(
    id: 1,
    prompt: 'What brought you here today?',
    position: 0,
    consumedRoundNumbers: [1],
  ),
  SessionPromptSchema(
    id: 2,
    prompt: 'Share a moment this week when you felt at home.',
    position: 1,
    consumedRoundNumbers: [2],
  ),
  SessionPromptSchema(
    id: 3,
    prompt: 'What would you like to let go of before we close?',
    position: 2,
    consumedRoundNumbers: [],
  ),
];

/// Local prompt list so the catalog can add, edit and reorder.
class _CatalogPrompts extends SessionPromptsController {
  _CatalogPrompts(this._initial);

  final SessionPromptsState _initial;
  var _nextId = 100;

  @override
  SessionPromptsState build(String sessionSlug) => _initial;

  void _replace(List<SessionPromptSchema> prompts) {
    state = state.copyWith(
      snapshot: SessionPromptsSchema(
        revision: (state.revision ?? 0) + 1,
        prompts: [
          for (final (index, prompt) in prompts.indexed)
            SessionPromptSchema(
              id: prompt.id,
              prompt: prompt.prompt,
              position: index,
              consumedRoundNumbers: prompt.consumedRoundNumbers,
            ),
        ],
      ),
    );
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> addPrompt(String text) async {
    _replace([
      ...state.prompts,
      SessionPromptSchema(
        id: _nextId++,
        prompt: text,
        position: state.prompts.length,
        consumedRoundNumbers: const [],
      ),
    ]);
    return true;
  }

  @override
  Future<bool> editPrompt(int id, String text) async {
    _replace([
      for (final prompt in state.prompts)
        if (prompt.id == id)
          SessionPromptSchema(
            id: id,
            prompt: text,
            position: prompt.position,
            consumedRoundNumbers: prompt.consumedRoundNumbers,
          )
        else
          prompt,
    ]);
    return true;
  }

  @override
  Future<bool> deletePrompt(int id) async {
    _replace([...state.prompts.where((prompt) => prompt.id != id)]);
    return true;
  }

  @override
  Future<bool> reorderPrompt(int id, int newIndex) async {
    final prompts = state.prompts.toList();
    final prompt = prompts.firstWhere((prompt) => prompt.id == id);
    prompts
      ..remove(prompt)
      ..insert(newIndex.clamp(0, prompts.length), prompt);
    _replace(prompts);
    return true;
  }
}

const _roomState = SessionRoomState(
  connection: ConnectionState(
    phase: SessionPhase.connected,
    state: RoomConnectionState.connected,
  ),
  participants: ParticipantsState(),
  turn: SessionTurnState(
    roomState: RoomState(
      sessionSlug: _sessionSlug,
      version: 1,
      status: RoomStatus.active,
      turnState: TurnState.speaking,
      statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
      talkingOrder: [],
      keeper: 'catalog-keeper',
      roundNumber: 2,
      roundPromptId: Omittable(2),
    ),
  ),
);

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    SessionPanelFrame(
      // Fresh prompt list per variant.
      key: ValueKey(args.variant),
      sheet: args.sheet,
      overrides: [
        currentSessionStateProvider.overrideWithValue(_roomState),
        sessionPromptsControllerProvider(_sessionSlug).overrideWith(
          () => _CatalogPrompts(switch (args.variant) {
            SessionPromptsVariant.prompts => const SessionPromptsState(
              snapshot: SessionPromptsSchema(revision: 1, prompts: _prompts),
            ),
            SessionPromptsVariant.empty => const SessionPromptsState(
              snapshot: SessionPromptsSchema(revision: 1, prompts: []),
            ),
            SessionPromptsVariant.loading => const SessionPromptsState(
              loading: true,
            ),
          }),
        ),
      ],
      child: child,
    ),
    args,
  ),
  builder: (context, args) =>
      SessionPromptsModal(sessionSlug: _sessionSlug, sheet: args.sheet),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Empty = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(
    variant: EnumArg(
      SessionPromptsVariant.empty,
      values: SessionPromptsVariant.values,
    ),
  ),
);

final $Loading = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(
    variant: EnumArg(
      SessionPromptsVariant.loading,
      values: SessionPromptsVariant.values,
    ),
  ),
);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
