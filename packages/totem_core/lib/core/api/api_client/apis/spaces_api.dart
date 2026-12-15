// GENERATED CODE - DO NOT MODIFY BY HAND

import 'dart:async';
import 'dart:convert';
import 'package:degenerate_runtime/degenerate_runtime.dart';
import '../models/category_filter_schema.dart';
import '../models/mobile_space_detail_schema.dart';
import '../models/paged_mobile_space_detail_schema.dart';
import '../models/resolve_conflicts_schema.dart';
import '../models/session_conflict_schema.dart';
import '../models/session_detail_schema.dart';
import '../models/session_feedback_schema.dart';
import '../models/session_prompts_schema.dart';
import '../models/session_prompts_stale_revision_schema.dart';
import '../models/session_prompts_update_schema.dart';
import '../models/space_schema2.dart';
import '../models/summary_spaces_schema.dart';

/// SpacesApi operations.
///
/// All operations return [ApiResult] - use pattern matching to handle
/// success, error, and exception cases.
final class SpacesApi with ApiExecutor {
  const SpacesApi(this.apiConfig);

  @override
  final ApiConfig apiConfig;

  /// Subscribe To Space
  ///
  /// `POST /api/mobile/protected/spaces/subscribe/{space_slug}`
  Future<ApiResult<bool, Never>> totemSpacesMobileApiSubscribeToSpace({
    required String spaceSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/spaces/subscribe/${Uri.encodeComponent(spaceSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return json as bool;
      },
    );
  }

  /// Unsubscribe To Space
  ///
  /// `DELETE /api/mobile/protected/spaces/subscribe/{space_slug}`
  Future<ApiResult<bool, Never>> totemSpacesMobileApiUnsubscribeToSpace({
    required String spaceSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'DELETE',
      path:
          '/api/mobile/protected/spaces/subscribe/${Uri.encodeComponent(spaceSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return json as bool;
      },
    );
  }

  /// List Subscriptions
  ///
  /// `GET /api/mobile/protected/spaces/subscribe`
  Future<ApiResult<List<SpaceSchema2>, Never>>
  totemSpacesMobileApiListSubscriptions({RequestOptions? options}) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/subscribe',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return (json as List<dynamic>)
            .map((e) => SpaceSchema2.fromJson(e as Map<String, dynamic>))
            .toList();
      },
    );
  }

  /// List Categories
  ///
  /// `GET /api/mobile/protected/spaces/categories`
  Future<ApiResult<List<CategoryFilterSchema>, Never>>
  totemSpacesMobileApiListCategories({RequestOptions? options}) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/categories',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return (json as List<dynamic>)
            .map(
              (e) => CategoryFilterSchema.fromJson(e as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  /// List Spaces
  ///
  /// `GET /api/mobile/protected/spaces/`
  Future<ApiResult<PagedMobileSpaceDetailSchema, Never>>
  totemSpacesMobileApiListSpaces({
    int? limit,
    int? offset,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (limit != null) {
      queryParameters['limit'] = limit.toString();
    }
    if (offset != null) {
      queryParameters['offset'] = offset.toString();
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return PagedMobileSpaceDetailSchema.fromJson(
          json as Map<String, dynamic>,
        );
      },
    );
  }

  /// Get Space Detail
  ///
  /// `GET /api/mobile/protected/spaces/space/{space_slug}`
  Future<ApiResult<MobileSpaceDetailSchema, Never>>
  totemSpacesMobileApiGetSpaceDetail({
    required String spaceSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/spaces/space/${Uri.encodeComponent(spaceSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return MobileSpaceDetailSchema.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  /// Get Keeper Spaces
  ///
  /// `GET /api/mobile/protected/spaces/keeper/{slug}/`
  Future<ApiResult<List<MobileSpaceDetailSchema>, Never>>
  totemSpacesMobileApiGetKeeperSpaces({
    required String slug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/keeper/${Uri.encodeComponent(slug)}/',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return (json as List<dynamic>)
            .map(
              (e) =>
                  MobileSpaceDetailSchema.fromJson(e as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  /// Get Session Detail
  ///
  /// `GET /api/mobile/protected/spaces/session/{event_slug}`
  Future<ApiResult<SessionDetailSchema, Never>>
  totemSpacesMobileApiGetSessionDetail({
    required String eventSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/spaces/session/${Uri.encodeComponent(eventSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionDetailSchema.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  /// Get Session Prompts
  ///
  /// `GET /api/mobile/protected/spaces/session/{event_slug}/prompts`
  Future<ApiResult<SessionPromptsSchema, Never>>
  totemSpacesMobileApiGetSessionPrompts({
    required String eventSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/spaces/session/${Uri.encodeComponent(eventSlug)}/prompts',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionPromptsSchema.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  /// Update Session Prompts
  ///
  /// `PUT /api/mobile/protected/spaces/session/{event_slug}/prompts`
  Future<ApiResult<SessionPromptsSchema, SessionPromptsStaleRevisionSchema>>
  totemSpacesMobileApiUpdateSessionPrompts({
    required String eventSlug,
    required SessionPromptsUpdateSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'PUT',
      path:
          '/api/mobile/protected/spaces/session/${Uri.encodeComponent(eventSlug)}/prompts',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionPromptsSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 409:
            final json = jsonDecode(response.body);
            return SessionPromptsStaleRevisionSchema.fromJson(
              json as Map<String, dynamic>,
            );
          default:
            return null;
        }
      },
    );
  }

  /// Post Session Feedback
  ///
  /// `POST /api/mobile/protected/spaces/session/{event_slug}/feedback`
  Future<ApiResult<void, Never>> totemSpacesMobileApiPostSessionFeedback({
    required String eventSlug,
    required SessionFeedbackSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/spaces/session/${Uri.encodeComponent(eventSlug)}/feedback',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(request, onSuccess: (_) {});
  }

  /// Get Sessions History
  ///
  /// `GET /api/mobile/protected/spaces/sessions/history`
  Future<ApiResult<List<SessionDetailSchema>, Never>>
  totemSpacesMobileApiGetSessionsHistory({RequestOptions? options}) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/sessions/history',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return (json as List<dynamic>)
            .map((e) => SessionDetailSchema.fromJson(e as Map<String, dynamic>))
            .toList();
      },
    );
  }

  /// Get Recommended Spaces
  ///
  /// `GET /api/mobile/protected/spaces/sessions/recommended`
  Future<ApiResult<List<SessionDetailSchema>, Never>>
  totemSpacesMobileApiGetRecommendedSpaces({
    int? limit,
    List<String>? categories,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (limit != null) {
      queryParameters['limit'] = limit.toString();
    }
    if (categories != null) {
      for (final item in categories) {
        queryParametersList.add(
          ApiQueryParameter(name: 'categories', value: item),
        );
      }
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/sessions/recommended',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return (json as List<dynamic>)
            .map((e) => SessionDetailSchema.fromJson(e as Map<String, dynamic>))
            .toList();
      },
    );
  }

  /// Get Spaces Summary
  ///
  /// `GET /api/mobile/protected/spaces/summary`
  Future<ApiResult<SummarySpacesSchema, Never>>
  totemSpacesMobileApiGetSpacesSummary({RequestOptions? options}) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/spaces/summary',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SummarySpacesSchema.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  /// Rsvp Confirm
  ///
  /// `POST /api/mobile/protected/spaces/rsvp/{event_slug}`
  Future<ApiResult<SessionDetailSchema, SessionConflictSchema>>
  totemSpacesMobileApiRsvpConfirm({
    required String eventSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/spaces/rsvp/${Uri.encodeComponent(eventSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionDetailSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 409:
            final json = jsonDecode(response.body);
            return SessionConflictSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Rsvp Cancel
  ///
  /// `DELETE /api/mobile/protected/spaces/rsvp/{event_slug}`
  Future<ApiResult<SessionDetailSchema, Never>> totemSpacesMobileApiRsvpCancel({
    required String eventSlug,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'DELETE',
      path:
          '/api/mobile/protected/spaces/rsvp/${Uri.encodeComponent(eventSlug)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionDetailSchema.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  /// Rsvp Resolve Conflicts
  ///
  /// `POST /api/mobile/protected/spaces/rsvp/{event_slug}/resolve-conflicts`
  Future<ApiResult<SessionDetailSchema, SessionConflictSchema>>
  totemSpacesMobileApiRsvpResolveConflicts({
    required String eventSlug,
    required ResolveConflictsSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/spaces/rsvp/${Uri.encodeComponent(eventSlug)}/resolve-conflicts',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return SessionDetailSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 409:
            final json = jsonDecode(response.body);
            return SessionConflictSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }
}
