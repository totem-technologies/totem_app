import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';

part 'session_prompts_repository.g.dart';

@Riverpod(keepAlive: true)
class SessionPromptsRepository extends _$SessionPromptsRepository {
  @override
  SessionPromptsRepository build() => this;

  Future<SessionPromptsSchema> getPrompts(String sessionSlug) {
    final apiService = ref.read(apiServiceProvider);
    return RepositoryUtils.handleApiCall(
      apiCall: () => apiService.spaces.totemSpacesMobileApiGetSessionPrompts(
        eventSlug: sessionSlug,
      ),
      operationName: 'get session prompts',
      shouldReport: _shouldReport,
    );
  }

  Future<SessionPromptsSchema> updatePrompts(
    String sessionSlug,
    SessionPromptsUpdateSchema body,
  ) {
    final apiService = ref.read(apiServiceProvider);
    return apiService.spaces
        .totemSpacesMobileApiUpdateSessionPrompts(
          eventSlug: sessionSlug,
          body: body,
        )
        .then((response) => response.dataOrThrow);
  }
}

bool _shouldReport(Object error) {
  return error is! ApiError ||
      (error.statusCode != 409 &&
          error.error is! SessionPromptsStaleRevisionSchema);
}
