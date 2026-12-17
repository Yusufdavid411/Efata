import 'dart:convert';
import 'package:http/http.dart' as http;
import 'efata_backend_config.dart';

class BrandTerms {
  static String passenger = 'Passenger';
  static String passengers = 'Passengers';
  static Future<void> load() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              EfataBackendConfig.apiOrigin,
            ).resolve('/api/live?config=brand'),
          )
          .timeout(const Duration(seconds: 2));
      if (response.statusCode != 200) return;
      final data = jsonDecode(response.body);
      if (data is! Map) return;
      String? label(String key) =>
          data[key] is String &&
              (data[key] as String).trim().isNotEmpty &&
              (data[key] as String).length < 50
          ? (data[key] as String).trim()
          : null;
      passenger = label('passenger') ?? passenger;
      passengers = label('passengers') ?? passengers;
    } catch (_) {
      /* The app remains usable without the public naming service. */
    }
  }
}
