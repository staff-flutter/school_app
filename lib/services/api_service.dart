import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response, FormData;
import 'package:get_storage/get_storage.dart';

import 'package:school_app/constants/api_constants.dart';

class ApiService extends GetxService {
  late Dio _dio;
  final _storage = GetStorage();
  
  Dio get dio => _dio; // Expose dio instance

  @override
  void onInit() {
    super.onInit();
    _dio = Dio(BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
    ));
    
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final skipAuth = options.extra['skipAuth'] == true;

        if (!skipAuth) {
          final token = _storage.read('token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
        }

        if (options.data != null) {
          final dataTypeName = options.data.runtimeType.toString();
          if (!dataTypeName.contains('FormData')) {
            options.headers['Content-Type'] = 'application/json';
          }
        } else {
          options.headers['Content-Type'] = 'application/json';
        }

        handler.next(options);
      },
      onResponse: (response, handler) {
        
        handler.next(response);
      },
      onError: (error, handler) {
        final skipAuth = error.requestOptions.extra['skipAuth'] == true;

        if (error.response?.statusCode == 401 && !skipAuth) {
          _storage.remove('token');
          _storage.remove('user');
          _storage.remove('userSchool');
          Future.delayed(const Duration(milliseconds: 100), () {
            if (Get.currentRoute != '/login') {
              Get.offAllNamed('/login');
            }
          });
        }
        handler.next(error);
      },
    ));
  }

  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    return await _dio.get(path, queryParameters: queryParameters);
  }

  Future<Response> post(String path, {
    dynamic data, Map<String, dynamic>? queryParameters,bool skipAuth = false,
  }) async {
    return await _dio.post(path, data: data, queryParameters: queryParameters,options: Options(extra: {'skipAuth': skipAuth}),);
  }

  Future<Response> put(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    return await _dio.put(path, data: data, queryParameters: queryParameters);
  }

  // Future<Response> delete(String path, {Map<String, dynamic>? queryParameters}) async {
  //   return await _dio.delete(path, queryParameters: queryParameters);
  // }
  Future<Response> delete(
      String url, {
        Map<String, dynamic>? queryParameters,
        dynamic data,
      }) {
    return dio.delete(
      url,
      queryParameters: queryParameters,
      data: data,
    );
  }

  Future<Response> patch(String path, {dynamic data, Map<String, dynamic>? queryParameters}) async {
    return await _dio.patch(path, data: data, queryParameters: queryParameters);
  }

  // Method to manually set token (useful after login)
  void setToken(String token) {
    _storage.write('token', token);
    
  }

  // Method to get current token
  String? getToken() {
    return _storage.read('token');
  }

  // Method to clear token
  void clearToken() {
    _storage.remove('token');
    _storage.remove('user');
    _storage.remove('userSchool');
    
  }
}