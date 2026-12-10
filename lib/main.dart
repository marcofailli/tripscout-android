import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import 'package:path_provider/path_provider.dart';

import 'core/cache.dart';
import 'core/engine.dart';
import 'core/geo.dart';
import 'core/hotels.dart';
import 'core/links.dart' as booking;
import 'core/place.dart';

const Color _red = Color(0xFFE9484D);
const Color _ink = Color(0xFF0E1218);
const Color _panel = Color(0xFF161C25);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TripscoutApp());
}

class TripscoutApp extends StatelessWidget {
  const TripscoutApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _red,
      brightness: Brightness.dark,
      surface: _ink,
    );
    return MaterialApp(
      title: 'tripscout',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _ink,
        cardTheme: const CardThemeData(color: _panel, elevation: 0),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _panel,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _red, width: 1.4),
          ),
        ),
      ),
      home: const SearchPage(),
    );
  }
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _home = TextEditingController(text: 'Prato');
  final _budget = TextEditingController();
  RangeValues _nights = const RangeValues(2, 4);
  late DateTime _from = DateTime.now().add(const Duration(days: 12));
  late DateTime _to = DateTime.now().add(const Duration(days: 40));
  final Set<String> _lodging = {'any'};
  int _adults = 1;
  bool _running = false;
  bool _onePerCity = true;
  String _status = '';
  List<TripOption> _options = const [];
  SearchStats? _stats;
  String? _error;

  /// Per le prove da riga di comando: `--dart-define=AUTO=Prato` compila e
  /// lancia la ricerca da sola. Non cambia nulla quando non e' impostata.
  static const String _autoTown = String.fromEnvironment('AUTO');

  AirportTable? _airports;
  DiskCache? _disk;
  List<Destination> _destinations = const [];

  @override
  void initState() {
    super.initState();
    _loadAssets();
  }

  Future<void> _loadAssets() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _disk = DiskCache(File('${dir.path}/tripscout-cache.json'));
    } catch (_) {
      _disk = null;
    }
    final airportBytes = await rootBundle.load('assets/airports.csv.gz');
    final citiesRaw = await rootBundle.loadString('assets/cities.json');
    final rows = jsonDecode(citiesRaw) as List;
    setState(() {
      _airports = AirportTable.fromGzipBytes(airportBytes.buffer.asUint8List());
      _destinations = [
        for (final row in rows)
          Destination(
            city: row['city'] as String,
            airports: (row['airports'] as List).cast<String>(),
            country: '${row['country']}',
            transfer: (row['transfer'] as num).toDouble(),
          )
      ];
    });
    if (_autoTown.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _home.text = _autoTown;
        _run();
      });
    }
  }

  Future<String> _get(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(url);
      request.headers.set(
        'User-Agent',
        url.host.contains('nominatim')
            ? 'tripscout-android/0.1 (+https://github.com/marcofailli/tripscout-android)'
            : requestHeaders['User-Agent']!,
      );
      final host = url.host;
      if (host.contains('google.com')) {
        // Senza questo cookie Google manda i browser "non riconosciuti" su
        // /travel/flights/unsupported, che non contiene nessuna tariffa.
        request.headers.set('Cookie',
            'CONSENT=YES+cb.20240101-00-p0.en+FX+000; '
            'SOCS=CAESHAgBEhJnd3NfMjAyNDAxMDEtMF9SQzIaAmVuIAEaBgiA_LyaBg');
        request.headers.set('Accept-Language', 'en-US,en;q=0.9');
        request.headers.set('Accept',
            'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8');
      }
      final response = await request.close();
      if (response.statusCode >= 400) throw StateError('HTTP ${response.statusCode}');
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _post(Uri url, String body, Map<String, String> headers) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(url);
      headers.forEach(request.headers.set);
      request.add(utf8.encode(body));
      final response = await request.close();
      if (response.statusCode >= 400) throw StateError('HTTP ${response.statusCode}');
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _run() async {
    if (_airports == null) {
      setState(() => _error = 'the airport table is still loading');
      return;
    }
    final label = _home.text.trim();
    if (label.isEmpty) {
      setState(() => _error = 'write where you are leaving from');
      return;
    }
    setState(() {
      _running = true;
      _error = null;
      _status = 'looking up "$label" on the map…';
      _options = const [];
      _stats = null;
    });
    try {
      final place = await Geocoder(_get).find(label);
      if (place == null) {
        setState(() {
          _running = false;
          _error = 'I cannot find "$label". Try "town, country".';
        });
        return;
      }
      setState(() => _status =
          '${place.label}: finding airports, low-cost fares and rooms…');
      final engine = Engine(
        airports: _airports!,
        get: _get,
        post: _post,
        disk: _disk,
        onProgress: (stage) {
          if (mounted) setState(() => _status = stage);
        },
      );
      final budget = double.tryParse(_budget.text.replaceAll(',', '.'));
      final result = await engine.search(Query(
        homeLabel: place.label,
        lat: place.lat,
        lon: place.lon,
        destinations: _destinations,
        windowStart: _from,
        windowEnd: _to,
        nightsMin: _nights.start.round(),
        nightsMax: _nights.end.round(),
        lodging: _lodging,
        adults: _adults,
        budgetTotal: (budget != null && budget > 0) ? budget : null,
        maxHotelLookups: 10,
        top: 12,
      ));
      setState(() {
        _options = result.options;
        _stats = result.stats;
        _status = '';
        _running = false;
        _error = _options.isEmpty
            ? (result.stats.notes.isEmpty
                ? 'nothing came back for those dates'
                : result.stats.notes.last)
            : null;
      });
    } catch (error) {
      setState(() {
        _running = false;
        _status = '';
        _error = 'search failed: $error';
      });
    }
  }

  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('no browser answered for this link')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _ink,
        title: Row(
          children: [
            Container(width: 4, height: 22, color: _red),
            const SizedBox(width: 10),
            const Text('tripscout', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.5)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
        children: [
          _section('leaving from', 'any town on earth — the airports near it are looked up'),
          TextField(controller: _home, textInputAction: TextInputAction.done),
          const SizedBox(height: 14),
          _section('when', '${_short(_from)} → ${_short(_to)} · ${_nights.start.round()}–${_nights.end.round()} nights'),
          Row(children: [
            Expanded(child: _dateButton(_from, (picked) => setState(() => _from = picked))),
            const SizedBox(width: 10),
            Expanded(child: _dateButton(_to, (picked) => setState(() => _to = picked))),
          ]),
          RangeSlider(
            values: _nights,
            min: 1,
            max: 7,
            divisions: 6,
            labels: RangeLabels('${_nights.start.round()}', '${_nights.end.round()}'),
            onChanged: (values) => setState(() => _nights = values),
          ),
          _section('sleep in', 'any of these'),
          Wrap(
            spacing: 8,
            children: [
              for (final kind in const ['any', 'hostel', 'hotel', 'apartment'])
                FilterChip(
                  label: Text(kind),
                  selected: _lodging.contains(kind),
                  onSelected: (_) => setState(() {
                    if (kind == 'any') {
                      _lodging
                        ..clear()
                        ..add('any');
                    } else {
                      _lodging.remove('any');
                      _lodging.contains(kind) ? _lodging.remove(kind) : _lodging.add(kind);
                      if (_lodging.isEmpty) _lodging.add('any');
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _budget,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'budget (optional)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _adults,
                decoration: const InputDecoration(labelText: 'people'),
                items: [for (var i = 1; i <= 4; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                onChanged: (value) => setState(() => _adults = value ?? 1),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _running ? null : _run,
            style: FilledButton.styleFrom(backgroundColor: _red, minimumSize: const Size.fromHeight(46)),
            child: Text(_running ? 'searching…' : 'find the trip'),
          ),
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Expanded(child: Text(_status, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.6)))),
              ]),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(10)),
                child: Text(_error!, style: const TextStyle(fontSize: 12)),
              ),
            ),
          if (_stats != null) _statsLine(_stats!),
          if (_options.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const Text('one card per city', style: TextStyle(fontSize: 12)),
                  const Spacer(),
                  Switch(
                    value: _onePerCity,
                    onChanged: (value) => setState(() => _onePerCity = value),
                  ),
                ],
              ),
            ),
          for (final option in _shown()) _optionCard(option),
        ],
      ),
    );
  }

  List<TripOption> _shown() {
    if (!_onePerCity) return _options;
    final best = <String, TripOption>{};
    for (final option in _options) {
      final current = best[option.destination.city];
      if (current == null || option.total < current.total) best[option.destination.city] = option;
    }
    final list = best.values.toList()..sort((a, b) => a.total.compareTo(b.total));
    return list;
  }

  Widget _section(String title, String hint) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title.toUpperCase(),
                style: TextStyle(fontSize: 11, letterSpacing: 1.1, color: Colors.white.withValues(alpha: 0.45))),
            Flexible(
              child: Text(hint,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.35))),
            ),
          ],
        ),
      );

  Widget _dateButton(DateTime value, void Function(DateTime) onPicked) => OutlinedButton(
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 400)),
          );
          if (picked != null) onPicked(picked);
        },
        child: Text(_short(value)),
      );

  Widget _statsLine(SearchStats stats) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text(
          '${stats.candidates} candidates · ${stats.fareRequests} fare calls · '
          '${stats.googleChecks} real fares (${stats.googleWins} cheaper elsewhere) · '
          '${stats.googleGaps} from other airports · '
          '${stats.hotelRequests} hotel calls · ${stats.cacheHits} cached · '
          '${(stats.elapsed.inMilliseconds / 1000).toStringAsFixed(0)} s'
          '${stats.hotelBlocked > 0 ? " · Google throttled ${stats.hotelBlocked}x" : ""}',
          style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.4)),
        ),
      );

  Widget _optionCard(TripOption option) {
    final portal = booking.stayPortal(option.stayKind, option.stayName, option.destination.city,
        option.depart, option.ret, _adults);
    return Card(
      margin: const EdgeInsets.only(top: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _red.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(option.destination.city,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Text('${option.total.toStringAsFixed(0)} €',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            Text(
                '${option.dates} · from ${option.originAirport} · ${option.carrier}'
                '${option.twoOneWays ? " · two one-way tickets" : ""}',
                style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.55))),
            const SizedBox(height: 8),
            Text(
              '${option.flight.toStringAsFixed(0)} € flight + ${option.stay.toStringAsFixed(0)} € stay '
              '(${option.stayName}) + ${option.access.toStringAsFixed(0)} € getting there '
              '+ ${option.transfer.toStringAsFixed(0)} € airport↔town',
              style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.75)),
            ),
            if (option.carrierHint != null) ...[
              const SizedBox(height: 6),
              Text(option.carrierHint!,
                  style: TextStyle(fontSize: 11, color: _red.withValues(alpha: 0.85))),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _linkChip('flight', booking.flightLink(
                    option.originAirport, option.destination.airports.first, option.depart, option.ret)),
                _linkChip(portal.label, portal.url),
                _linkChip('google hotels', booking.googleHotelsLink(option.stayName, option.destination.city)),
                _linkChip('to the airport', booking.groundLink(_home.text.trim(), option.originAirport)),
                _linkChip('airport → town', booking.transferLink(option.originAirport, option.destination.city)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _linkChip(String label, String url) => InkWell(
        onTap: () => _open(url),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _red.withValues(alpha: 0.6)),
          ),
          child: Text(label, style: const TextStyle(fontSize: 11, color: _red, fontWeight: FontWeight.w600)),
        ),
      );

  static String _short(DateTime day) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${day.day} ${months[day.month - 1]}';
  }
}
