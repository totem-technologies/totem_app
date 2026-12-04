// GENERATED CODE - DO NOT MODIFY BY HAND

import 'dart:async';
import 'dart:convert';
import 'package:degenerate_runtime/degenerate_runtime.dart';
import '../models/admission_decision_input.dart';
import '../models/admission_snapshot.dart';
import '../models/admission_view.dart';
import '../models/event_request.dart';
import '../models/join_response.dart';
import '../models/remove_participant_payload.dart';
import '../models/remove_reason.dart';
import '../models/room_error_response.dart';
import '../models/room_state.dart';

/// RoomsApi operations.
///
/// All operations return [ApiResult] - use pattern matching to handle
/// success, error, and exception cases.
final class RoomsApi with ApiExecutor {
  const RoomsApi(this.apiConfig);

  @override
  final ApiConfig apiConfig;

  /// Submit a state transition event
  ///
  /// All state mutations go through this endpoint. The server validates the transition, persists it, and broadcasts the new state to LiveKit. A ban can commit even if LiveKit removal returns an error. Fetch the state; if the participant is banned, retry POST /{session_slug}/remove/{participant_identity}?reason=ban rather than replaying the ban event.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/event`
  Future<ApiResult<RoomState, RoomErrorResponse>> totemRoomsApiPostEvent({
    required String sessionSlug,
    required EventRequest body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/event',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return RoomState.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Get current room state
  ///
  /// Returns the current state snapshot. Used by clients on reconnect or as a fallback poll when LiveKit data messages may have been missed.
  ///
  /// `GET /api/mobile/protected/rooms/{session_slug}/state`
  Future<ApiResult<RoomState, RoomErrorResponse>> totemRoomsApiGetState({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/state',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return RoomState.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Reconcile room state
  ///
  /// Keeper-only command that reconciles room state with connected LiveKit participants and broadcasts the resulting state.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/state/reconcile`
  Future<ApiResult<RoomState, RoomErrorResponse>> totemRoomsApiReconcileRoom({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/state/reconcile',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return RoomState.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Join a session room
  ///
  /// Returns a LiveKit access token. Creates the Room if needed.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/join`
  Future<ApiResult<JoinResponse, RoomErrorResponse>> totemRoomsApiJoinRoom({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/join',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return JoinResponse.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Mute a participant
  ///
  /// Keeper mutes a specific participant's audio.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/mute/{participant_identity}`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiMute({
    required String sessionSlug,
    required String participantIdentity,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/mute/${Uri.encodeComponent(participantIdentity)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Disable a participant's camera
  ///
  /// Keeper disables a specific participant's camera.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/disable-camera/{participant_identity}`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiDisableCamera({
    required String sessionSlug,
    required String participantIdentity,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/disable-camera/${Uri.encodeComponent(participantIdentity)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Mute all participants
  ///
  /// Keeper mutes everyone except themselves.
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/mute-all`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiMuteAll({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/mute-all',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Remove a participant
  ///
  /// Emits a remove event to a specific participant
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/remove/{participant_identity}`
  Future<ApiResult<RemoveParticipantPayload, RoomErrorResponse>>
  totemRoomsApiRemove({
    required String sessionSlug,
    required String participantIdentity,
    RemoveReason? reason,
    String? requestId,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (reason != null) {
      queryParameters['reason'] = reason.toJson();
    }
    if (requestId != null) {
      queryParameters['request_id'] = requestId;
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/remove/${Uri.encodeComponent(participantIdentity)}',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return RemoveParticipantPayload.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Get My Admission
  ///
  /// `GET /api/mobile/protected/rooms/{session_slug}/admission/me`
  Future<ApiResult<AdmissionView, RoomErrorResponse>>
  totemRoomsApiGetMyAdmission({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission/me',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return AdmissionView.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Get Admission
  ///
  /// `GET /api/mobile/protected/rooms/{session_slug}/admission`
  Future<ApiResult<AdmissionSnapshot, RoomErrorResponse>>
  totemRoomsApiGetAdmission({
    required String sessionSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return AdmissionSnapshot.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Update Settings
  ///
  /// `PATCH /api/mobile/protected/rooms/{session_slug}/admission/settings`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiUpdateSettings({
    required String sessionSlug,
    required bool approvalRequired,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    queryParameters['approval_required'] = approvalRequired.toString();

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'PATCH',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission/settings',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Decide
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/admission/decision`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiDecide({
    required String sessionSlug,
    required AdmissionDecisionInput body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission/decision',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Cancel
  ///
  /// `DELETE /api/mobile/protected/rooms/{session_slug}/admission/entries/{request_id}`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiCancel({
    required String sessionSlug,
    required String requestId,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'DELETE',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission/entries/${Uri.encodeComponent(requestId)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Sync
  ///
  /// `POST /api/mobile/protected/rooms/{session_slug}/admission/sync`
  Future<ApiResult<void, RoomErrorResponse>> totemRoomsApiSync({
    required String sessionSlug,
    String? identity,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (identity != null) {
      queryParameters['identity'] = identity;
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/rooms/${Uri.encodeComponent(sessionSlug)}/admission/sync',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 409 || 500 || 503 || 504:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }
}
