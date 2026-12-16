import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/cache_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';
import 'package:totem_core/shared/logger.dart';

part 'space_repository.g.dart';

bool _isRecoverableNetworkFailure(Object error) =>
    error is AppNetworkException ||
    (error is ApiError && error.statusCode >= 500);

bool _isExpectedRsvpConfirmConflict(Object error) =>
    error is ApiError<dynamic, dynamic> &&
    error.statusCode == 409 &&
    error.error is SessionConflictSchema;

@Riverpod(keepAlive: true)
Future<List<MobileSpaceDetailSchema>> listSpaces(Ref ref) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final cache = ref.read(cacheServiceProvider);

  try {
    final response = await RepositoryUtils.handleApiCall(
      apiCall: () => mobileApiService.spaces.totemSpacesMobileApiListSpaces(),
      operationName: 'list spaces',
      retryOnNetworkError: true,
    );
    final spaces = response.items;

    cache.saveSpaces(spaces);

    return spaces;
  } catch (error) {
    if (!_isRecoverableNetworkFailure(error)) rethrow;
    final cachedSpaces = await cache.getSpaces();
    if (cachedSpaces != null) {
      return cachedSpaces;
    } else {
      rethrow;
    }
  }
}

@riverpod
Future<SessionDetailSchema> session(Ref ref, String sessionSlug) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<SessionDetailSchema>(
    apiCall: () => mobileApiService.spaces.totemSpacesMobileApiGetSessionDetail(
      eventSlug: sessionSlug,
    ),
    operationName: 'get event detail',
    retryOnNetworkError: true,
    diagnostics: {'event_slug': sessionSlug},
  );
}

@riverpod
Future<MobileSpaceDetailSchema> space(Ref ref, String spaceSlug) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<MobileSpaceDetailSchema>(
    apiCall: () => mobileApiService.spaces.totemSpacesMobileApiGetSpaceDetail(
      spaceSlug: spaceSlug,
    ),
    operationName: 'get space detail',
    retryOnNetworkError: true,
    diagnostics: {'space_slug': spaceSlug},
  );
}

@riverpod
Future<List<SpaceSchema>> listSubscribedSpaces(Ref ref) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final cache = ref.read(cacheServiceProvider);
  try {
    final spaces = await RepositoryUtils.handleApiCall<List<SpaceSchema>>(
      apiCall: () =>
          mobileApiService.spaces.totemSpacesMobileApiListSubscriptions(),
      operationName: 'list subscribed spaces',
      retryOnNetworkError: true,
    );
    cache.saveSubscribedSpaces(spaces);
    return spaces;
  } catch (error) {
    if (!_isRecoverableNetworkFailure(error)) rethrow;
    final cachedSpaces = await cache.getSubscribedSpaces();
    if (cachedSpaces != null) {
      return cachedSpaces;
    } else {
      rethrow;
    }
  }
}

@Riverpod(keepAlive: true)
class SpaceRepository extends _$SpaceRepository {
  @override
  void build() {}

  Future<bool> subscribe(String spaceSlug) async {
    final api = ref.read(apiServiceProvider);
    final success = await RepositoryUtils.handleApiCall<bool>(
      apiCall: () =>
          api.spaces.totemSpacesMobileApiSubscribeToSpace(spaceSlug: spaceSlug),
      operationName: 'subscribe to space',
      diagnostics: {'space_slug': spaceSlug},
    );
    if (success) ref.invalidate(listSubscribedSpacesProvider);
    return success;
  }

  Future<bool> unsubscribe(String spaceSlug) async {
    final api = ref.read(apiServiceProvider);
    final success = await RepositoryUtils.handleApiCall<bool>(
      apiCall: () => api.spaces.totemSpacesMobileApiUnsubscribeToSpace(
        spaceSlug: spaceSlug,
      ),
      operationName: 'unsubscribe from space',
      diagnostics: {'space_slug': spaceSlug},
    );
    if (success) ref.invalidate(listSubscribedSpacesProvider);
    return success;
  }

  Future<bool> confirmRsvp(String sessionSlug) async {
    final api = ref.read(apiServiceProvider);
    try {
      final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
        apiCall: () =>
            api.spaces.totemSpacesMobileApiRsvpConfirm(eventSlug: sessionSlug),
        operationName: 'confirm RSVP for $sessionSlug',
        diagnostics: {'event_slug': sessionSlug},
        shouldReport: (error) => !_isExpectedRsvpConfirmConflict(error),
      );
      return session.attending;
    } on ApiError<SessionDetailSchema, SessionConflictSchema> catch (error) {
      final conflict = error.error;
      if (error.statusCode == 409 && conflict != null) {
        throw RsvpConflictException(conflict, cause: error);
      }
      rethrow;
    }
  }

  Future<bool> cancelRsvp(String sessionSlug) async {
    final api = ref.read(apiServiceProvider);
    final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
      apiCall: () =>
          api.spaces.totemSpacesMobileApiRsvpCancel(eventSlug: sessionSlug),
      operationName: 'cancel RSVP for $sessionSlug',
      diagnostics: {'event_slug': sessionSlug},
    );
    return session.attending;
  }

  Future<bool> forceConfirmRsvp(
    String sessionSlug,
    List<String> conflictingSessionSlugs,
  ) async {
    final api = ref.read(apiServiceProvider);
    final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
      apiCall: () => api.spaces.totemSpacesMobileApiRsvpResolveConflicts(
        eventSlug: sessionSlug,
        body: ResolveConflictsSchema(
          conflictingSessionSlugs: conflictingSessionSlugs,
        ),
      ),
      operationName: 'switch RSVP to $sessionSlug',
      diagnostics: {
        'event_slug': sessionSlug,
        'conflicting_session_slugs': conflictingSessionSlugs,
      },
    );
    return session.attending;
  }
}

@riverpod
Future<List<MobileSpaceDetailSchema>> listSpacesByKeeper(
  Ref ref,
  String keeperSlug,
) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<List<MobileSpaceDetailSchema>>(
    apiCall: () => mobileApiService.spaces.totemSpacesMobileApiGetKeeperSpaces(
      slug: keeperSlug,
    ),
    operationName: 'list spaces by keeper',
    retryOnNetworkError: true,
    diagnostics: {'keeper_slug': keeperSlug},
  );
}

@riverpod
Future<List<SessionDetailSchema>> listSessionsHistory(Ref ref) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final cache = ref.read(cacheServiceProvider);

  try {
    final sessions =
        await RepositoryUtils.handleApiCall<List<SessionDetailSchema>>(
          apiCall: () =>
              mobileApiService.spaces.totemSpacesMobileApiGetSessionsHistory(),
          operationName: 'list sessions history',
          retryOnNetworkError: true,
        );
    cache.saveSessionsHistory(sessions);
    return sessions;
  } catch (error) {
    if (!_isRecoverableNetworkFailure(error)) rethrow;
    final cachedSessions = await cache.getSessionsHistory();
    if (cachedSessions != null) {
      return cachedSessions;
    } else {
      rethrow;
    }
  }
}

// TODO(totem): These hard coded categories should be fetched from the API.
// It is safe for now since there are only a few spaces to categorize.
enum SpaceCategories {
  allies('allies'),
  loveAndEmotions('love-emotions'),
  mothers('mothers'),
  queer('queer'),
  selfImprovement('self-improvement');

  const SpaceCategories(this.slug);

  final String slug;
}

@riverpod
Future<List<SessionDetailSchema>> getRecommendedSessions(
  Ref ref, {
  Set<SpaceCategories>? topics,
  int? limit,
}) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<List<SessionDetailSchema>>(
    apiCall: () =>
        mobileApiService.spaces.totemSpacesMobileApiGetRecommendedSpaces(
          categories: topics?.map((topic) => topic.slug).toList(),
          limit: limit,
        ),
    operationName: 'get recommended sessions',
    maxRetries: 0,
    timeout: const Duration(seconds: 5),
    diagnostics: {
      if (topics != null)
        'topics': topics.map((topic) => topic.slug).toList(growable: false),
    },
  );
}

@Riverpod(keepAlive: true)
Future<SummarySpacesSchema> spacesSummary(Ref ref) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final cache = ref.read(cacheServiceProvider);

  try {
    final summary = await RepositoryUtils.handleApiCall<SummarySpacesSchema>(
      apiCall: () =>
          mobileApiService.spaces.totemSpacesMobileApiGetSpacesSummary(),
      operationName: 'get spaces summary',
      retryOnNetworkError: true,
    );

    cache.saveSpacesSummary(summary);

    return summary;
  } catch (error) {
    if (!_isRecoverableNetworkFailure(error)) rethrow;
    final cachedSummary = await cache.getSpacesSummary();
    if (cachedSummary != null) {
      logger.w('Using cached spaces summary due to error', error: error);
      return cachedSummary;
    } else {
      rethrow;
    }
  }
}

/// Indicates that an RSVP could not be confirmed because the user is already
/// attending another session at the same time.
final class RsvpConflictException implements Exception {
  const RsvpConflictException(this.conflict, {this.cause});

  final SessionConflictSchema conflict;
  final Object? cause;
}
