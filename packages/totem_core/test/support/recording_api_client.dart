import 'package:totem_core/core/api/api_client/api_client.dart';

class RecordingApiClient implements ApiClient {
  RecordingApiClient(this.respond);

  final Future<ApiResponse> Function(ApiRequest request) respond;
  final requests = <ApiRequest>[];

  @override
  Future<ApiResponse> send(ApiRequest request) {
    requests.add(request);
    return respond(request);
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) =>
      throw UnsupportedError('Streaming is not used by this test.');

  @override
  Uri get baseUrl => Uri.parse('https://test.example.com');

  @override
  Future<void> close() async {}
}
