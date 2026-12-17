import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/efata_backend_config.dart';
import '../models/efata_api_models.dart';
import 'efata_session.dart';

typedef EfataTokenProvider = Future<String?> Function({required bool refresh});

class EfataApiException implements Exception {
  const EfataApiException(this.code, {required this.statusCode});

  final String code;
  final int statusCode;

  @override
  String toString() => 'EfataApiException($statusCode, $code)';
}

class EfataApiClient {
  EfataApiClient({
    http.Client? httpClient,
    EfataTokenProvider? tokenProvider,
    String apiOrigin = EfataBackendConfig.apiOrigin,
  }) : _httpClient = httpClient ?? http.Client(),
       _tokenProvider = tokenProvider ?? EfataSession.instance.token,
       _apiOrigin = Uri.parse(apiOrigin);

  static final instance = EfataApiClient();

  final http.Client _httpClient;
  final EfataTokenProvider _tokenProvider;
  final Uri _apiOrigin;

  Future<Map<String, dynamic>> readNotifications() => _request(
    'GET',
    '/api/me',
    query: const {'notifications': '1'},
  ).timeout(const Duration(seconds: 15));
  Future<void> markNotificationsRead(String before) async {
    await _request(
      'PATCH',
      '/api/me',
      body: {'notificationsReadBefore': before},
    );
  }

  Future<EfataAccount> getMe() async {
    final json = await _request('GET', '/api/me');
    return EfataAccount.fromJson(_map(json['account']));
  }

  Future<EfataAccount> updateProfile(Map<String, dynamic> fields) async {
    final json = await _request('PATCH', '/api/me', body: fields);
    return EfataAccount.fromJson(_map(json['account']));
  }

  Future<void> savePreferences(Map<String, bool> changes) async {
    final json = await _request(
      'PATCH',
      '/api/me',
      body: {'preferences': changes},
    );
    final saved = _map(json['preferences']);
    if (changes.entries.any((entry) => saved[entry.key] != entry.value)) {
      throw const EfataApiException('preferences_not_saved', statusCode: 503);
    }
  }

  Future<void> requestEmailChange(String email) async {
    await _request('PATCH', '/api/me', body: {'email': email});
  }

  Future<Map<String, dynamic>> readSupport({
    String? id,
    int page = 1,
    int messagePage = 1,
  }) => _request(
    'GET',
    '/api/support',
    query: {
      if (id != null) 'id': id,
      if (page != 1) 'page': '$page',
      if (messagePage != 1) 'messagePage': '$messagePage',
    },
  ).timeout(const Duration(seconds: 20));

  Future<String> writeSupport(Map<String, dynamic> fields) async {
    final result = await _request(
      'POST',
      '/api/support',
      body: fields,
    ).timeout(const Duration(seconds: 25));
    final id = _map(result['request'])['id'];
    if (id is! String || id.isEmpty) {
      throw const EfataApiException('invalid_server_response', statusCode: 502);
    }
    return id;
  }

  Future<EfataAccount> bootstrapAccount({String? role}) async {
    final json = await _request(
      'POST',
      '/api/account-bootstrap',
      body: {if (role != null) 'role': role},
    );
    return EfataAccount.fromJson(_map(json['account']));
  }

  Future<Map<String, dynamic>> discoverTransport({
    required String service,
    String? state,
    String? destinationState,
    double? lat,
    double? lng,
  }) => _request(
    'GET',
    '/api/orders',
    query: {
      'transport': service,
      if (state != null) 'state': state,
      if (destinationState != null) 'destinationState': destinationState,
      if (lat != null && lng != null) 'lat': lat.toStringAsFixed(3),
      if (lat != null && lng != null) 'lng': lng.toStringAsFixed(3),
    },
  ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> readTransportBookings({
    String scope = 'active',
    int page = 1,
  }) => _request(
    'GET',
    '/api/orders',
    query: {
      'transport': 'passenger',
      'bookings': '1',
      'scope': scope,
      if (page != 1) 'page': '$page',
    },
  ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> readTransportBookingMessages(String reference) =>
      _request(
        'GET',
        '/api/orders',
        query: {'transport': 'booking-messages', 'reference': reference},
      ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> sendTransportBookingMessage({
    required String reference,
    required String body,
    required String clientKey,
  }) => _request(
    'POST',
    '/api/orders',
    query: const {'transport': 'booking-messages'},
    body: {
      'reference': reference,
      'kind': 'message',
      'body': body,
      'clientKey': clientKey,
    },
  ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> readCargoQuotes() =>
      _request('GET', '/api/cargo-quotes').timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> requestCargoQuote(Map<String, dynamic> fields) =>
      _request(
        'POST',
        '/api/cargo-quotes',
        body: {...fields, 'action': 'request'},
      ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> startTransportCheckout(String departureId) =>
      _request(
        'POST',
        '/api/orders',
        query: const {'transport': 'passenger'},
        body: {'action': 'checkout-start', 'departureId': departureId},
      ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> verifyTransportCheckout(String reference) =>
      _request(
        'POST',
        '/api/orders',
        query: const {'transport': 'passenger'},
        body: {'action': 'checkout-verify', 'reference': reference},
      ).timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> holdTransportSeats({
    required String departureId,
    required Object selection,
  }) => _request(
    'POST',
    '/api/orders',
    query: const {'transport': 'passenger'},
    body: {
      'action': 'hold-seats',
      'departureId': departureId,
      'selection': selection,
    },
  ).timeout(const Duration(seconds: 20));

  Future<EfataOrderPage> listOrders({
    String scope = 'mine',
    String? status,
    int page = 1,
  }) async {
    final json = await _request(
      'GET',
      '/api/orders',
      query: {
        'scope': scope,
        'page': '$page',
        if (status != null) 'status': status,
      },
    );
    return EfataOrderPage.fromJson(json);
  }

  Future<List<EfataOrder>> listAllOrders({
    String scope = 'mine',
    String? status,
    int maxPages = 20,
  }) async {
    if (maxPages < 1) return const <EfataOrder>[];

    final orders = <EfataOrder>[];
    var page = 1;
    while (page <= maxPages) {
      final result = await listOrders(scope: scope, status: status, page: page);
      orders.addAll(result.orders);
      final nextPage = result.nextPage;
      if (nextPage == null || nextPage <= page) break;
      page = nextPage;
    }
    return List<EfataOrder>.unmodifiable(orders);
  }

  Future<EfataOrder> getOrder(String orderId) async {
    final json = await _request('GET', '/api/orders', query: {'id': orderId});
    return EfataOrder.fromJson(_map(json['order']));
  }

  Future<String?> getParcelPhoto(String orderId) async {
    final json = await _request(
      'GET',
      '/api/orders',
      query: {'id': orderId, 'includePhoto': '1'},
    );
    return _map(json['order'])['parcelPhoto'] as String?;
  }

  Future<EfataRideAvailability> rideAvailability({
    required double pickupLat,
    required double pickupLng,
    required String rideClass,
  }) async {
    final json = await _request(
      'POST',
      '/api/ride-availability',
      body: {
        'pickup': {'lat': pickupLat, 'lng': pickupLng},
        'rideClass': rideClass,
      },
    ).timeout(const Duration(seconds: 15));
    return EfataRideAvailability.fromJson(_map(json['availability']));
  }

  Future<EfataRideQuote> quoteRide({
    required String pickup,
    required double pickupLat,
    required double pickupLng,
    required String dropoff,
    required double dropoffLat,
    required double dropoffLng,
  }) async {
    final json = await _request(
      'POST',
      '/api/ride-booking',
      body: {
        'action': 'quote',
        'pickup': {'label': pickup, 'lat': pickupLat, 'lng': pickupLng},
        'dropoff': {'label': dropoff, 'lat': dropoffLat, 'lng': dropoffLng},
      },
    ).timeout(const Duration(seconds: 25));
    return EfataRideQuote.fromJson(_map(json['quote']));
  }

  Future<EfataOrder> bookRide({
    required String quoteId,
    required String rideClass,
    required String paymentMethod,
    DateTime? scheduledFor,
  }) async {
    final json = await _request(
      'POST',
      '/api/ride-booking',
      body: {
        'action': 'book',
        'quoteId': quoteId,
        'rideClass': rideClass,
        'paymentMethod': paymentMethod,
        if (scheduledFor != null)
          'scheduledFor': scheduledFor.toUtc().toIso8601String(),
      },
    ).timeout(const Duration(seconds: 25));
    return EfataOrder.fromJson(_map(json['order']));
  }

  Future<EfataOrder> createOrder({
    required String pickup,
    required double pickupLat,
    required double pickupLng,
    required String dropoff,
    required double dropoffLat,
    required double dropoffLng,
    required String item,
    required String vehicleType,
    required String paymentMethod,
    required double amount,
    DateTime? scheduledFor,
    String? parcelPhoto,
  }) async {
    final json = await _request(
      'POST',
      '/api/orders',
      body: {
        'pickup': {'label': pickup, 'lat': pickupLat, 'lng': pickupLng},
        'dropoff': {'label': dropoff, 'lat': dropoffLat, 'lng': dropoffLng},
        'item': item,
        'vehicleType': vehicleType,
        'paymentMethod': paymentMethod,
        'amount': amount,
        if (parcelPhoto != null) 'parcelPhoto': parcelPhoto,
        if (scheduledFor != null)
          'scheduledFor': scheduledFor.toUtc().toIso8601String(),
      },
    );
    return EfataOrder.fromJson(_map(json['order']));
  }

  Future<EfataOrder> transitionOrder(
    String orderId,
    String action, {
    bool? paymentReceived,
  }) async {
    final json = await _request(
      'POST',
      '/api/order-action',
      body: {
        'orderId': orderId,
        'action': action,
        if (paymentReceived != null) 'paymentReceived': paymentReceived,
      },
    );
    return EfataOrder.fromJson(_map(json['order']));
  }

  Future<EfataDriverEarnings> getDriverEarnings() async {
    final json = await _request('GET', '/api/driver-earnings');
    return EfataDriverEarnings.fromJson(_map(json['earnings']));
  }

  Future<EfataDriverEarnings> requestDriverWithdrawal({
    double? amount,
    bool withdrawAll = false,
  }) async {
    final json = await _request(
      'POST',
      '/api/driver-earnings',
      body: {
        'action': 'withdraw',
        'withdrawAll': withdrawAll,
        if (!withdrawAll) 'amount': amount,
      },
    );
    return EfataDriverEarnings.fromJson(_map(json['earnings']));
  }

  Future<EfataMessagePage> listMessages(String orderId, {int page = 1}) async {
    final json = await _request(
      'GET',
      '/api/messages',
      query: {'orderId': orderId, 'page': '$page'},
    );
    return EfataMessagePage.fromJson(json);
  }

  Future<EfataMessage> sendMessage(String orderId, String text) async {
    final json = await _request(
      'POST',
      '/api/messages',
      body: {'orderId': orderId, 'text': text},
    );
    return EfataMessage.fromJson(_map(json['message']));
  }

  Future<void> markMessagesRead(String orderId) async {
    await _request('PATCH', '/api/messages', body: {'orderId': orderId});
  }

  Future<EfataDriverTracking> setDriverAvailability({
    required bool online,
    double? lat,
    double? lng,
    double? heading,
  }) async {
    final json = await _request(
      'POST',
      '/api/driver-availability',
      body: {
        'online': online,
        if (lat != null && lng != null)
          'location': {
            'lat': lat,
            'lng': lng,
            if (heading != null) 'heading': heading,
          },
      },
    );
    return EfataDriverTracking.fromJson(_map(json['availability']));
  }

  Future<EfataDriverTracking> updateDriverLocation({
    required double lat,
    required double lng,
    double? heading,
  }) async {
    final json = await _request(
      'POST',
      '/api/driver-location',
      body: {'lat': lat, 'lng': lng, if (heading != null) 'heading': heading},
    );
    return EfataDriverTracking.fromJson(_map(json['tracking']));
  }

  Future<EfataDriverTracking?> getDriverLocation(String orderId) async {
    final json = await _request(
      'GET',
      '/api/driver-location',
      query: {'orderId': orderId},
    );
    final tracking = json['tracking'];
    return tracking is Map
        ? EfataDriverTracking.fromJson(tracking.cast<String, dynamic>())
        : null;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    var response = await _send(
      method,
      path,
      query: query,
      body: body,
      refreshToken: false,
    );
    if (response.statusCode == 401) {
      response = await _send(
        method,
        path,
        query: query,
        body: body,
        refreshToken: true,
      );
    }
    final decoded = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EfataApiException(
        decoded['error']?.toString() ?? 'request_failed',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    required bool refreshToken,
  }) async {
    final token = await _tokenProvider(refresh: refreshToken);
    if (token == null || token.isEmpty) {
      throw const EfataApiException('session_required', statusCode: 401);
    }
    final uri = _apiOrigin.replace(
      path: path,
      queryParameters: query?.isEmpty == false ? query : null,
    );
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };
    final encodedBody = body == null ? null : jsonEncode(body);
    return switch (method) {
      'GET' => _httpClient.get(uri, headers: headers),
      'POST' => _httpClient.post(uri, headers: headers, body: encodedBody),
      'PATCH' => _httpClient.patch(uri, headers: headers, body: encodedBody),
      _ => throw ArgumentError.value(method, 'method'),
    };
  }

  static Map<String, dynamic> _decode(String body) {
    if (body.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map
          ? decoded.cast<String, dynamic>()
          : <String, dynamic>{};
    } on FormatException {
      throw const EfataApiException('invalid_server_response', statusCode: 502);
    }
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : <String, dynamic>{};

  void close() => _httpClient.close();
}
