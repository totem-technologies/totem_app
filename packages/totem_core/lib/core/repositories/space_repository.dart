import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/cache_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';
import 'package:totem_core/shared/logger.dart';

part 'space_repository.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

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
Future<List<SpaceSchema2>> listSubscribedSpaces(Ref ref) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final cache = ref.read(cacheServiceProvider);
  try {
    final spaces = await RepositoryUtils.handleApiCall<List<SpaceSchema2>>(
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

@riverpod
Future<bool> subscribeToSpace(Ref ref, String spaceSlug) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<bool>(
    apiCall: () => mobileApiService.spaces.totemSpacesMobileApiSubscribeToSpace(
      spaceSlug: spaceSlug,
    ),
    operationName: 'subscribe to space',
    diagnostics: {'space_slug': spaceSlug},
  );
}

@riverpod
Future<bool> unsubscribeFromSpace(Ref ref, String spaceSlug) async {
  final mobileApiService = ref.read(apiServiceProvider);
  final success = await RepositoryUtils.handleApiCall<bool>(
    apiCall: () => mobileApiService.spaces
        .totemSpacesMobileApiUnsubscribeToSpace(spaceSlug: spaceSlug),
    operationName: 'unsubscribe from space',
    diagnostics: {'space_slug': spaceSlug},
  );

  if (ref.mounted) {
    final refreshable = ref.refresh(listSubscribedSpacesProvider.future);
    await refreshable;
  }

  return success;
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

@riverpod
Future<List<CategoryFilterSchema>> listSpaceCategories(Ref ref) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<List<CategoryFilterSchema>>(
    apiCall: () => mobileApiService.spaces.totemSpacesMobileApiListCategories(),
    operationName: 'list space categories',
    retryOnNetworkError: true,
  );
}

@immutable
final class CategorySlugs {
  CategorySlugs(Iterable<String> slugs)
    : slugs = List.unmodifiable(slugs.toSet().toList()..sort());

  final List<String> slugs;

  @override
  bool operator ==(Object other) =>
      other is CategorySlugs && listEquals(slugs, other.slugs);

  @override
  int get hashCode => Object.hashAll(slugs);
}

@riverpod
Future<List<SessionDetailSchema>> getRecommendedSessions(
  Ref ref, {
  CategorySlugs? categorySlugs,
  int? limit,
}) {
  final mobileApiService = ref.read(apiServiceProvider);
  return RepositoryUtils.handleApiCall<List<SessionDetailSchema>>(
    apiCall: () =>
        mobileApiService.spaces.totemSpacesMobileApiGetRecommendedSpaces(
          categories: categorySlugs?.slugs,
          limit: limit,
        ),
    operationName: 'get recommended sessions',
    maxRetries: 0,
    timeout: const Duration(seconds: 5),
    diagnostics: {if (categorySlugs != null) 'categories': categorySlugs.slugs},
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

@Riverpod(retry: _noRetry)
Future<bool> rsvpConfirm(Ref ref, String sessionSlug) async {
  final mobileApiService = ref.read(apiServiceProvider);

  try {
    final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
      apiCall: () => mobileApiService.spaces.totemSpacesMobileApiRsvpConfirm(
        eventSlug: sessionSlug,
      ),
      operationName: 'confirm RSVP for $sessionSlug',
      diagnostics: {'event_slug': sessionSlug},
      // A conflict is an expected response only for the initial RSVP request.
      // Resolve-conflicts and all other calls retain the default reporting.
      shouldReport: (error) => !_isExpectedRsvpConfirmConflict(error),
    );
    return session.attending;
  } on ApiError<SessionDetailSchema, SessionConflictSchema> catch (error) {
    final conflictingSession = error.error;
    if (error.statusCode == 409 && conflictingSession != null) {
      throw RsvpConflictException(conflictingSession, cause: error);
    }

    return false;
  } catch (_) {
    return false;
  }
}

/// Indicates that an RSVP could not be confirmed because the user is already
/// attending another session at the same time.
final class RsvpConflictException implements Exception {
  const RsvpConflictException(this.conflict, {this.cause});

  final SessionConflictSchema conflict;
  final Object? cause;
}

@riverpod
Future<bool> rsvpCancel(Ref ref, String sessionSlug) async {
  final mobileApiService = ref.read(apiServiceProvider);

  try {
    final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
      apiCall: () => mobileApiService.spaces.totemSpacesMobileApiRsvpCancel(
        eventSlug: sessionSlug,
      ),
      operationName: 'cancel RSVP for $sessionSlug',
      diagnostics: {'event_slug': sessionSlug},
    );
    return session.attending;
  } catch (_) {
    return false;
  }
}

@riverpod
Future<bool> rsvpForceConfirm(
  Ref ref,
  String sessionSlug,
  List<String> conflictingSessionSlugs,
) async {
  final mobileApiService = ref.read(apiServiceProvider);

  try {
    final session = await RepositoryUtils.handleApiCall<SessionDetailSchema>(
      apiCall: () =>
          mobileApiService.spaces.totemSpacesMobileApiRsvpResolveConflicts(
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
  } catch (_) {
    return false;
  }
}
