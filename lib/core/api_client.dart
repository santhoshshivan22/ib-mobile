import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// The only place that calls the network — mirrors the role
/// `web/src/lib/apiClient.ts` plays on web, so parity with
/// `api-contract.md` stays easy to audit endpoint-by-endpoint.
class ApiClient {
  ApiClient._(this._dio);

  static ApiClient? _instance;

  factory ApiClient() {
    _instance ??= ApiClient._(
      Dio(BaseOptions(baseUrl: dotenv.env['API_BASE_URL'] ?? 'http://localhost:4000')),
    );
    return _instance!;
  }

  final Dio _dio;

  /// Called once, right after Clerk hands back a session token getter.
  /// The API expects `Authorization: Bearer <clerk session jwt>` on every
  /// request except `GET /api/health` (server/src/middleware/requireAuth.ts).
  void setTokenProvider(Future<String?> Function() getToken) {
    _dio.interceptors.clear();
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await getToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  Future<Response<dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _dio.get(path, queryParameters: query);

  Future<Response<dynamic>> post(String path, {Object? data}) => _dio.post(path, data: data);

  Future<Response<dynamic>> put(String path, {Object? data}) => _dio.put(path, data: data);

  Future<Response<dynamic>> patch(String path, {Object? data}) => _dio.patch(path, data: data);

  Future<Response<dynamic>> delete(String path) => _dio.delete(path);

  /// For endpoints that return raw bytes rather than JSON, e.g.
  /// `GET /api/users/:id/avatar` — still carries the auth header via the
  /// same interceptor, since a bare `Image.network` can't attach one.
  Future<Response<List<int>>> getBytes(String path) =>
      _dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
}

/// Every endpoint responds with `ApiResponse<T>` (`{ data?, error? }`, see
/// api-contract.md) on failure too — this pulls the server's own message
/// out of a caught [DioException] so callers can surface it verbatim
/// instead of a generic "something went wrong".
String apiErrorMessage(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['error'] is String) {
      return data['error'] as String;
    }
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout) {
      return 'Could not reach the server. Please check your connection and try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}
