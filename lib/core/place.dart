import 'dart:convert';

/// Da un nome di paese alle coordinate (Nominatim/OpenStreetMap, nessuna chiave).
///
/// Un'app che chiede "da dove parti?" non puo' pretendere coordinate: si scrive
/// "Agerola" o "Barolo". Regole di cortesia: un UA dichiarato, una richiesta al
/// secondo, risultato in cache.
class Place {
  const Place(this.label, this.displayName, this.lat, this.lon);

  final String label;
  final String displayName;
  final double lat;
  final double lon;

  @override
  String toString() => '$label ($lat, $lon)';
}

typedef HttpGet = Future<String> Function(Uri url);

class Geocoder {
  Geocoder(this._get, {this.minInterval = const Duration(seconds: 1)});

  final HttpGet _get;
  final Duration minInterval;
  final Map<String, (DateTime, Place)> _cache = {};
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  static Uri endpoint(String query) => Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'jsonv2',
        'limit': '1',
        'accept-language': 'en',
      });

  Future<Place?> find(String place) async {
    final cleaned = place.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return null;
    final key = cleaned.toLowerCase();
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < const Duration(days: 30)) {
      return cached.$2;
    }
    final wait = minInterval - DateTime.now().difference(_last);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _last = DateTime.now();
    final body = await _get(endpoint(cleaned));
    final place_ = parse(body, cleaned);
    if (place_ != null) _cache[key] = (DateTime.now(), place_);
    return place_;
  }

  static Place? parse(String body, String label) {
    dynamic data;
    try {
      data = jsonDecode(body);
    } catch (_) {
      return null;
    }
    if (data is! List || data.isEmpty) return null;
    final first = data.first;
    if (first is! Map) return null;
    final lat = double.tryParse('${first['lat']}');
    final lon = double.tryParse('${first['lon']}');
    if (lat == null || lon == null) return null;
    final display = '${first['display_name'] ?? label}';
    final short = display.split(',').first.trim();
    return Place(short.isEmpty ? label : short, display, lat, lon);
  }
}
