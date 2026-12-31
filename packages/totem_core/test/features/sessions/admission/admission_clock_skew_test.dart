import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';

const _sender = 'sender';
const _recipient = 'recipient';

AdmissionPacket? _decode(AdmissionPacket packet, DateTime receiverNow) =>
    AdmissionProtocol.decode(
      AdmissionProtocol.encode(packet),
      senderIdentity: _sender,
      now: receiverNow,
    );

void main() {
  final now = DateTime.utc(2031, 6, 15, 12);

  test('request lifetime remains valid across sender clock offsets', () {
    final expiresAt = now.add(AdmissionProtocol.requestLifetime);
    final request = AdmissionRequest(
      id: 'request',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: expiresAt,
      displayName: 'Sender',
    );

    check(_decode(request, now.add(const Duration(seconds: 3)))).isNotNull();
    check(_decode(request, now.add(const Duration(seconds: 30)))).isNotNull();
    check(
      _decode(request, now.subtract(const Duration(seconds: 3))),
    ).isNotNull();
    check(
      _decode(request, now.subtract(const Duration(seconds: 30))),
    ).isNotNull();
  });

  test('roster lifetime remains valid across sender clock offsets', () {
    final expiresAt = now.add(AdmissionProtocol.lifetime);
    final rosterRequest = AdmissionRosterRequest(
      id: 'roster-request',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: expiresAt,
      sessionIdentity: 'session',
    );

    check(
      _decode(rosterRequest, now.add(const Duration(seconds: 3))),
    ).isNotNull();
    check(
      _decode(rosterRequest, now.add(const Duration(seconds: 30))),
    ).isNotNull();
    check(
      _decode(rosterRequest, now.subtract(const Duration(seconds: 3))),
    ).isNotNull();
    check(
      _decode(rosterRequest, now.subtract(const Duration(seconds: 30))),
    ).isNotNull();
  });

  test(
    'other request-lifetime packets remain valid across sender clock offsets',
    () {
      final expiresAt = now.add(AdmissionProtocol.requestLifetime);
      final decision = AdmissionDecision(
        id: 'decision',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
        approved: true,
      );
      final cancel = AdmissionCancel(
        id: 'cancel',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
      );
      final joined = AdmissionJoined(
        id: 'joined',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
      );
      final joinFailed = AdmissionJoinFailed(
        id: 'join-failed',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
      );

      check(
        _decode(decision, now.add(const Duration(seconds: 30))),
      ).isNotNull();
      check(_decode(cancel, now.add(const Duration(seconds: 30)))).isNotNull();
      check(_decode(joined, now.add(const Duration(seconds: 30)))).isNotNull();
      check(
        _decode(joinFailed, now.add(const Duration(seconds: 30))),
      ).isNotNull();
      check(
        _decode(decision, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
      check(
        _decode(cancel, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
      check(
        _decode(joined, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
      check(
        _decode(joinFailed, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
    },
  );

  test(
    'roster snapshots and updates remain valid across sender clock offsets',
    () {
      final expiresAt = now.add(AdmissionProtocol.lifetime);
      final snapshot = AdmissionRosterSnapshot(
        id: 'roster-snapshot',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
        sessionIdentity: 'session',
        keeperGeneration: 'generation',
        revision: 1,
        members: const ['member'],
      );
      final updated = AdmissionRosterUpdated(
        id: 'roster-updated',
        senderIdentity: _sender,
        recipientIdentity: _recipient,
        expiresAt: expiresAt,
        sessionIdentity: 'session',
        keeperGeneration: 'generation',
        revision: 1,
        members: const ['member'],
      );

      check(
        _decode(snapshot, now.add(const Duration(seconds: 30))),
      ).isNotNull();
      check(_decode(updated, now.add(const Duration(seconds: 30)))).isNotNull();
      check(
        _decode(snapshot, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
      check(
        _decode(updated, now.subtract(const Duration(seconds: 30))),
      ).isNotNull();
    },
  );

  test('request clock-skew allowance ends at its lifetime horizon', () {
    final horizon = now.add(
      AdmissionProtocol.maxRequestLifetime + AdmissionProtocol.maxClockSkew,
    );
    final requestAtHorizon = AdmissionRequest(
      id: 'request-at-horizon',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: horizon,
      displayName: 'Sender',
    );
    final requestPastHorizon = AdmissionRequest(
      id: 'request-past-horizon',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: horizon.add(const Duration(milliseconds: 1)),
      displayName: 'Sender',
    );

    check(_decode(requestAtHorizon, now)).isNotNull();
    check(_decode(requestPastHorizon, now)).isNull();
  });

  test('roster clock-skew allowance ends at its lifetime horizon', () {
    final horizon = now.add(
      AdmissionProtocol.maxLifetime + AdmissionProtocol.maxClockSkew,
    );
    final rosterAtHorizon = AdmissionRosterRequest(
      id: 'roster-at-horizon',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: horizon,
      sessionIdentity: 'session',
    );
    final rosterPastHorizon = AdmissionRosterRequest(
      id: 'roster-past-horizon',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: horizon.add(const Duration(milliseconds: 1)),
      sessionIdentity: 'session',
    );

    check(_decode(rosterAtHorizon, now)).isNotNull();
    check(_decode(rosterPastHorizon, now)).isNull();
  });

  test('request expiring at receiver now is invalid', () {
    final request = AdmissionRequest(
      id: 'request',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: now,
      displayName: 'Sender',
    );

    check(_decode(request, now)).isNull();
  });

  test('roster request expiring at receiver now is invalid', () {
    final rosterRequest = AdmissionRosterRequest(
      id: 'roster-request',
      senderIdentity: _sender,
      recipientIdentity: _recipient,
      expiresAt: now,
      sessionIdentity: 'session',
    );

    check(_decode(rosterRequest, now)).isNull();
  });
}
