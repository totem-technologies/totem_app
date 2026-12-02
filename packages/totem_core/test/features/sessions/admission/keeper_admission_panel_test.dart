import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_panel.dart';

AdmissionEntry _entry(String id, String name) => AdmissionEntry(
  user: PublicUserSchema(
    name: Omittable(name),
    profileAvatarType: ProfileAvatarTypeEnum.td,
    dateCreated: DateTime.utc(2024),
  ),
  requestId: id,
);

void main() {
  testWidgets('Retry recovers an initially failed admission snapshot', (
    tester,
  ) async {
    var retryCount = 0;
    var requests = <AdmissionEntry>[];
    Object? error = StateError('snapshot failed');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => KeeperAdmissionPanel(
              requests: requests,
              onDecision: (_, _) async {},
              onAdmitAll: () async {},
              onClose: () {},
              busy: false,
              desktop: true,
              error: error,
              onRetry: () {
                retryCount++;
                setState(() {
                  requests = [_entry('recovered', 'Alice')];
                  error = null;
                });
              },
            ),
          ),
        ),
      ),
    );

    check(find.text('Retry').evaluate()).isNotEmpty();
    check(find.text('Alice').evaluate()).isEmpty();

    await tester.tap(find.text('Retry'));
    await tester.pump();

    check(retryCount).equals(1);
    check(find.text('Alice').evaluate()).isNotEmpty();
    check(find.text('Retry').evaluate()).isEmpty();

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Keeper can decide on a request or admit the full queue', (
    tester,
  ) async {
    final requests = [_entry('one', 'Alice'), _entry('two', 'Bob')];
    final decisions = <String>[];
    var admittedAll = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KeeperAdmissionPanel(
            requests: requests,
            onDecision: (entry, approve) async {
              decisions.add('${entry.requestId}:$approve');
            },
            onAdmitAll: () async => admittedAll = true,
            onClose: () {},
            busy: false,
            desktop: true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Admit').first);
    await tester.tap(find.text('Admit all'));
    check(decisions).deepEquals(['one:true']);
    check(admittedAll).isTrue();

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
