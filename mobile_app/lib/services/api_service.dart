import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiService {
  String baseUrl;
  String? token;

  ApiService({required this.baseUrl, this.token});

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{};
    if (jsonBody) headers['Content-Type'] = 'application/json';
    if (token != null && token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<dynamic> _handleResponse(http.Response resp) async {
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      if (resp.body.isEmpty) return null;
      return jsonDecode(utf8.decode(resp.bodyBytes));
    }
    String msg = 'Request failed';
    try {
      final err = jsonDecode(utf8.decode(resp.bodyBytes));
      msg = err['detail']?.toString() ?? msg;
    } catch (_) {}
    throw ApiException(resp.statusCode, msg);
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String language = 'ar',
  }) async {
    final resp = await http.post(
      _uri('/api/v1/auth/register'),
      headers: _headers(),
      body: jsonEncode({
        'email': email,
        'password': password,
        'full_name': fullName,
        'phone': phone,
        'preferred_language': language,
      }),
    );
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final resp = await http.post(
      _uri('/api/v1/auth/login'),
      headers: _headers(),
      body: jsonEncode({'email': email, 'password': password}),
    );
    return await _handleResponse(resp);
  }

  Future<void> forgotPassword(String email) async {
    final resp = await http.post(
      _uri('/api/v1/auth/forgot-password'),
      headers: _headers(),
      body: jsonEncode({'email': email}),
    );
    await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> getProfile() async {
    final resp = await http.get(_uri('/api/v1/auth/me'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> fields) async {
    final resp = await http.patch(
      _uri('/api/v1/auth/me'),
      headers: _headers(),
      body: jsonEncode(fields),
    );
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> getDashboard() async {
    final resp = await http.get(_uri('/api/v1/emergencies/dashboard'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<List<dynamic>> listApartments() async {
    final resp = await http.get(_uri('/api/v1/apartments'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> createApartment(Map<String, dynamic> body) async {
    final resp = await http.post(
      _uri('/api/v1/apartments'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> updateApartment(String id, Map<String, dynamic> body) async {
    final resp = await http.patch(
      _uri('/api/v1/apartments/$id'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<void> deleteApartment(String id) async {
    final resp = await http.delete(_uri('/api/v1/apartments/$id'), headers: _headers());
    await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> uploadFloorPlanPdf(
    String apartmentId,
    String fileName,
    Uint8List bytes,
  ) async {
    final req = http.MultipartRequest('POST', _uri('/api/v1/apartments/$apartmentId/floor-plan'));
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
    final streamed = await req.send();
    final resp = await http.Response.fromStream(streamed);
    return await _handleResponse(resp);
  }

  Future<Uint8List> downloadFloorPlanBytes(String apartmentId) async {
    final resp = await http.get(
      _uri('/api/v1/apartments/$apartmentId/floor-plan'),
      headers: _headers(jsonBody: false),
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return resp.bodyBytes;
    }
    throw ApiException(resp.statusCode, 'Could not load PDF floor plan');
  }

  Future<Map<String, dynamic>> createRoom(String apartmentId, Map<String, dynamic> body) async {
    final resp = await http.post(
      _uri('/api/v1/apartments/$apartmentId/rooms'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> updateRoom(
      String apartmentId, String roomId, Map<String, dynamic> body) async {
    final resp = await http.patch(
      _uri('/api/v1/apartments/$apartmentId/rooms/$roomId'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<List<dynamic>> listSensors() async {
    final resp = await http.get(_uri('/api/v1/sensors'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> registerSensor(Map<String, dynamic> body) async {
    final resp = await http.post(
      _uri('/api/v1/sensors'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<void> deleteSensor(String sensorId) async {
    final resp = await http.delete(_uri('/api/v1/sensors/$sensorId'), headers: _headers());
    await _handleResponse(resp);
  }

  Future<List<dynamic>> listRobots() async {
    final resp = await http.get(_uri('/api/v1/robots'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> registerRobot(Map<String, dynamic> body) async {
    final resp = await http.post(
      _uri('/api/v1/robots'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<List<dynamic>> listEvents() async {
    final resp = await http.get(_uri('/api/v1/emergencies'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<void> resolveEvent(String eventId, String? notes) async {
    final resp = await http.post(
      _uri('/api/v1/emergencies/$eventId/resolve'),
      headers: _headers(),
      body: jsonEncode({'notes': notes}),
    );
    await _handleResponse(resp);
  }

  Future<List<dynamic>> listNotifications() async {
    final resp = await http.get(_uri('/api/v1/notifications'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<void> markAllNotificationsRead() async {
    final resp = await http.post(_uri('/api/v1/notifications/read-all'), headers: _headers());
    await _handleResponse(resp);
  }

  Future<List<dynamic>> listContacts() async {
    final resp = await http.get(_uri('/api/v1/contacts'), headers: _headers());
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> createContact(Map<String, dynamic> body) async {
    final resp = await http.post(
      _uri('/api/v1/contacts'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return await _handleResponse(resp);
  }

  Future<void> deleteContact(String id) async {
    final resp = await http.delete(_uri('/api/v1/contacts/$id'), headers: _headers());
    await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> triggerSimulation(String scenario, {String? apartmentId}) async {
    final resp = await http.post(
      _uri('/api/v1/simulation/trigger'),
      headers: _headers(),
      body: jsonEncode({'scenario': scenario, 'apartment_id': apartmentId}),
    );
    return await _handleResponse(resp);
  }

  Future<Map<String, dynamic>> bootstrapSimulation() async {
    final resp = await http.post(_uri('/api/v1/simulation/bootstrap'), headers: _headers());
    return await _handleResponse(resp);
  }
}
