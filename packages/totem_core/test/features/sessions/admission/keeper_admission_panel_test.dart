import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_panel.dart';
import 'package:totem_core/features/sessions/admission/session_admission_list.dart';
import 'package:totem_core/features/sessions/widgets/background.dart';

List<AdmissionRequest> _requests(int count) => List.generate(
  count,
  (index) => AdmissionRequest(
    id: 'request-$index',
    senderIdentity: 'guest-$index',
    recipientIdentity: 'keeper',
    expiresAt: DateTime.utc(2030),
    displayName: 'Guest $index',
  ),
);

Widget _host({
  required List<AdmissionRequest> requests,
  required Widget child,
}) => ProviderScope(
  overrides: [
    for (final request in requests)
      userProfileProvider(request.senderIdentity).overrideWith(
        (ref) => PublicUserSchema(
          profileAvatarType: ProfileAvatarTypeEnum.td,
          dateCreated: DateTime.utc(2024),
        ),
      ),
  ],
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  testWidgets('portrait queue stays compact and can admit the last guest', (
    tester,
  ) async {
    const count = 8;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = _requests(count);
    String? admitted;
    await tester.pumpWidget(
      _host(
        requests: requests,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: KeeperAdmissionPanel(
            requests: requests,
            onDecision: (request, approve) async {
              if (approve) admitted = request.id;
            },
            onAdmitAll: () {},
            onClose: () {},
            busy: false,
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Admit').last);
    await tester.tap(find.text('Admit').last);
    check(admitted).equals(requests.last.id);
    check(tester.takeException()).isNull();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  for (final count in [1, 8]) {
    testWidgets(
      'phone sheet at large text stacks actions under guest $count and admits',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final requests = _requests(count);
        final decisions = <(AdmissionRequest, bool)>[];
        await tester.pumpWidget(
          _host(
            requests: requests,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 640 * 0.9),
                child: KeeperAdmissionPanel(
                  requests: requests,
                  onDecision: (request, approve) async =>
                      decisions.add((request, approve)),
                  onAdmitAll: () {},
                  onClose: () {},
                  busy: false,
                  sheet: true,
                ),
              ),
            ),
          ),
        );
        check(tester.takeException()).isNull();

        final admit = find.text('Admit').last;
        await tester.ensureVisible(admit);
        await tester.pump();
        check(tester.getTopLeft(admit).dy).isGreaterOrEqual(
          tester.getBottomLeft(find.text('Guest ${count - 1}')).dy,
        );
        await tester.tap(admit);
        check(decisions.single.$1).identicalTo(requests.last);
        check(decisions.single.$2).isTrue();
        check(tester.takeException()).isNull();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  testWidgets('desktop panel keeps a guest and their actions on one row', (
    tester,
  ) async {
    final requests = _requests(1);
    await tester.pumpWidget(
      _host(
        requests: requests,
        child: Align(
          alignment: Alignment.topRight,
          child: SizedBox(
            width: 412,
            height: 600,
            child: KeeperAdmissionPanel(
              requests: requests,
              onDecision: (_, _) async {},
              onAdmitAll: () {},
              onClose: () {},
              busy: false,
            ),
          ),
        ),
      ),
    );

    final name = tester.getRect(find.text('Guest 0'));
    final admit = tester.getRect(find.text('Admit'));
    check(admit.top).isLessThan(name.bottom);
    check(admit.bottom).isGreaterThan(name.top);
    check(tester.takeException()).isNull();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'embedded panel fills its rail with readable text in active Session',
    (tester) async {
      final request = AdmissionRequest(
        id: 'request',
        senderIdentity: 'guest',
        recipientIdentity: 'keeper',
        expiresAt: DateTime.utc(2030),
        displayName: 'Guest',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider(request.senderIdentity).overrideWith(
              (ref) => PublicUserSchema(
                profileAvatarType: ProfileAvatarTypeEnum.td,
                dateCreated: DateTime.utc(2024),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 380,
                height: 500,
                child: RoomBackground(
                  status: RoomStatus.active,
                  child: Material(
                    color: AppTheme.cream,
                    child: KeeperAdmissionPanel(
                      requests: [request],
                      onDecision: (_, _) async {},
                      onAdmitAll: () {},
                      onClose: () {},
                      busy: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      check(
        tester.getSize(find.byType(KeeperAdmissionPanel)).height,
      ).equals(500);
      final surfaceLuminance = AppTheme.cream.computeLuminance();
      for (final label in ['Waiting to join', '1 person', 'Guest']) {
        final textColor = tester.widget<Text>(find.text(label)).style!.color!;
        check(
          (surfaceLuminance + 0.05) / (textColor.computeLuminance() + 0.05),
        ).isGreaterOrEqual(4.5);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('ignores actions for a request removed before the tap', (
    tester,
  ) async {
    final request = AdmissionRequest(
      id: 'request',
      senderIdentity: 'guest',
      recipientIdentity: 'keeper',
      expiresAt: DateTime.utc(2030),
      displayName: 'Guest',
    );
    final requests = ValueNotifier<List<AdmissionRequest>>([request]);
    addTearDown(requests.dispose);
    var decisions = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProfileProvider('guest').overrideWith(
            (ref) => PublicUserSchema(
              profileAvatarType: ProfileAvatarTypeEnum.td,
              dateCreated: DateTime.utc(2024),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<List<AdmissionRequest>>(
              valueListenable: requests,
              builder: (context, current, child) => KeeperAdmissionPanel(
                requests: current,
                onDecision: (_, _) async => decisions++,
                onAdmitAll: () {},
                onClose: () {},
                busy: false,
              ),
            ),
          ),
        ),
      ),
    );
    final staleActions = tester.widget<SessionAdmissionList>(
      find.byType(SessionAdmissionList),
    );
    requests.value = [];
    await tester.pump();
    staleActions.onAdmit!('request');
    staleActions.onDecline!('request');
    await tester.pump();
    check(decisions).equals(0);
    check(tester.takeException()).isNull();
    check(find.byType(AlertDialog).evaluate()).isEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keeper can decide separately and admit the remaining queue', (
    tester,
  ) async {
    final requests = [
      AdmissionRequest(
        id: 'one',
        senderIdentity: 'alice',
        recipientIdentity: 'keeper',
        expiresAt: DateTime.utc(2026, 10, 19, 12, 2),
        displayName: 'Alice',
      ),
      AdmissionRequest(
        id: 'two',
        senderIdentity: 'bob',
        recipientIdentity: 'keeper',
        expiresAt: DateTime.utc(2026, 10, 19, 12, 3),
        displayName: 'Bob',
      ),
    ];
    final decisions = <String>[];
    var admittedAll = false;
    var dismissed = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          for (final request in requests)
            userProfileProvider(request.senderIdentity).overrideWith(
              (ref) => PublicUserSchema(
                profileAvatarType: ProfileAvatarTypeEnum.td,
                dateCreated: DateTime.utc(2024),
              ),
            ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: KeeperAdmissionPanel(
              requests: requests,
              onDecision: (request, approve) async {
                decisions.add('${request.id}:$approve');
              },
              onAdmitAll: () => admittedAll = true,
              onClose: () => dismissed = true,
              busy: false,
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Admit').first);
    await tester.tap(find.text('Admit').first);
    await tester.ensureVisible(find.text('Decline').last);
    await tester.tap(find.text('Decline').last);
    await tester.pumpAndSettle();
    check(decisions).deepEquals(['one:true']);
    await tester.tap(find.text('Decline').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Admit all'));
    await tester.tap(find.text('Admit all'));
    await tester.tap(find.byTooltip('Close admission'));
    check(decisions).deepEquals(['one:true', 'two:false']);
    check(admittedAll).isTrue();
    check(dismissed).isTrue();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
