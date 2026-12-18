import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:webview_flutter/webview_flutter.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/ai.dart';
import 'core/cache.dart';
import 'core/catalog.dart';
import 'core/engine.dart';
import 'core/intent.dart';
import 'core/network.dart';
import 'core/geo.dart';
import 'core/hotels.dart';
import 'core/links.dart' as booking;
import 'core/notifier.dart';
import 'core/place.dart';
import 'core/web_lodging.dart';
import 'ui/strings.dart';

// Palette da viaggio: blu notte, teal e sabbia. Niente rosso.
const Color _ink = Color(0xFF0B1B2B);
const Color _panel = Color(0xFF12283A);
const Color _teal = Color(0xFF2FB8A6);
const Color _sand = Color(0xFFF2B65A);
const Color _text = Color(0xFFE6F0F4);
const Color _track = Color(0xFF1B3448);

/// Testo tenue: bianco-sporco con alpha. A 0.65 su pannello il contrasto e'
/// circa 6:1, a 0.72 e' circa 7:1; sempre sopra il 4.5:1 richiesto.
Color _muted([double alpha = 0.72]) => _text.withValues(alpha: alpha);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TripscoutApp());
}

class TripscoutApp extends StatelessWidget {
  const TripscoutApp({super.key, this.initialOptions = const [], this.notifier});

  /// Solo per i test: carte gia' pronte senza passare dalla rete.
  final List<TripOption> initialOptions;

  /// Solo per i test: un no-op al posto delle notifiche vere.
  final SearchNotifier? notifier;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _teal,
      brightness: Brightness.dark,
      primary: _teal,
      onPrimary: _ink,
      secondary: _sand,
      onSecondary: _ink,
      surface: _ink,
      onSurface: _text,
    );
    return MaterialApp(
      title: 'Tripscout',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _ink,
        canvasColor: _ink,
        appBarTheme: const AppBarTheme(
          backgroundColor: _ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: _text,
        ),
        cardTheme: const CardThemeData(
          color: _panel,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _panel,
          labelStyle: TextStyle(color: _muted(0.72)),
          floatingLabelStyle: const TextStyle(color: _teal),
          hintStyle: TextStyle(color: _muted(0.65)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: _teal.withValues(alpha: 0.65)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _teal, width: 1.4),
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? _teal : _muted(0.8)),
          trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? _teal.withValues(alpha: 0.45) : _track),
          trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? _teal : _teal.withValues(alpha: 0.65)),
        ),
      ),
      home: SearchPage(initialOptions: initialOptions, notifier: notifier),
    );
  }
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialOptions = const [], this.notifier});

  final List<TripOption> initialOptions;
  final SearchNotifier? notifier;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with WidgetsBindingObserver {
  final _home = TextEditingController(text: 'Prato');
  late final _where = TextEditingController(text: tr('where_default'));
  RangeValues _nights = const RangeValues(2, 4);
  late DateTime _from = DateTime.now().add(const Duration(days: 12));
  late DateTime _to = DateTime.now().add(const Duration(days: 40));
  final Set<String> _lodging = {'any'};
  AiConfig _ai = const AiConfig();
  WebViewController? _web;
  WebViewScraper? _scraper;
  WebLodging? _webLodging;
  int _adults = 1;
  bool _running = false;
  bool _onePerCity = true;
  bool _inForeground = true;
  int _searchEpoch = 0;
  late final SearchNotifier _notifier = widget.notifier ?? LocalNotifier();
  bool _rich = false;
  String _langChoice = 'system';
  String _status = '';
  List<TripOption> _options = const [];
  SearchStats? _stats;
  String? _error;

  /// Per le prove da riga di comando: `--dart-define=AUTO=Prato` compila e
  /// lancia la ricerca da sola. Non cambia nulla quando non e' impostata.
  static const String _autoTown = String.fromEnvironment('AUTO');
  static const String _bakedKey = String.fromEnvironment('AI_KEY');

  AirportTable? _airports;
  DiskCache? _disk;
  DestinationCatalog? _catalog;
  RouteNetwork? _network;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_notifier.prepare());
    if (widget.initialOptions.isNotEmpty) {
      _options = List<TripOption>.of(widget.initialOptions);
    }
    // Su un telefono la WebView c'e'; nei test (che girano sul computer)
    // no, e li' Booking e Airbnb restano fuori: si usa solo Google.
    try {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        // Un browser da computer: con lo user agent di un telefono Airbnb
        // serve una pagina diversa, senza le schede che sappiamo leggere.
        ..setUserAgent('Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36');
      _scraper = WebViewScraper(_web!);
      _webLodging = WebLodging(_scraper!);
    } catch (_) {
      _web = null;
      _webLodging = null;
    }
    _loadAssets();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
  }

  Future<void> _loadAssets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString('tripscout-lang');
      if (savedLang != null && savedLang != _langChoice) {
        _applyLanguage(savedLang, persist: false);
      }
      final saved = prefs.getString('tripscout-ai');
      if (saved != null && saved.isNotEmpty) {
        _ai = AiConfig.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      } else if (_bakedKey.isNotEmpty) {
        // Chiave messa in fase di compilazione (--dart-define=AI_KEY=...):
        // cosi' l'app funziona appena installata senza doverla digitare.
        _ai = const AiConfig(key: _bakedKey, model: AiConfig.defaultModel, baseUrl: AiConfig.defaultBaseUrl);
      }
    } catch (_) {
      // senza preferenze resta il parser locale
    }
    try {
      final dir = await getApplicationSupportDirectory();
      _disk = DiskCache(File('${dir.path}/tripscout-cache.json'));
    } catch (_) {
      _disk = null;
    }
    final airportBytes = await rootBundle.load('assets/airports.csv.gz');
    final routeBytes = await rootBundle.load('assets/routes.csv.gz');
    final citiesRaw = await rootBundle.loadString('assets/cities.json');
    final rows = jsonDecode(citiesRaw) as List;
    // Le 49 citta' restano solo per il prezzo del transfer aeroporto->centro
    // che avevamo misurato; le destinazioni vere vengono dagli aeroporti.
    final transfers = <String, double>{};
    for (final row in rows) {
      for (final code in (row['airports'] as List).cast<String>()) {
        transfers[code] = (row['transfer'] as num).toDouble();
      }
    }
    setState(() {
      _airports = AirportTable.fromGzipBytes(airportBytes.buffer.asUint8List());
      _catalog = DestinationCatalog(_airports!, transfers: transfers);
      _network = RouteNetwork.fromGzipBytes(routeBytes.buffer.asUint8List());
    });
    if (_autoTown.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _home.text = _autoTown;
        _run();
      });
    }
  }

  void _applyLanguage(String choice, {bool persist = true}) {
    final oldDefault = tr('where_default');
    setLanguage(choice);
    _langChoice = choice;
    if (_where.text == oldDefault) _where.text = tr('where_default');
    if (persist) unawaited(_saveLanguage(choice));
    if (mounted) setState(() {});
  }

  Future<void> _saveLanguage(String choice) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tripscout-lang', choice);
    } catch (_) {
      // senza preferenze (es. nei test) la scelta vale per questa sessione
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
      setState(() => _error = tr('loading_airports'));
      return;
    }
    final label = _home.text.trim();
    if (label.isEmpty) {
      setState(() => _error = tr('need_town'));
      return;
    }
    // Una ricerca nuova annulla quella vecchia: il risultato che arriva tardi
    // ha un epoch diverso e viene buttato via.
    final epoch = ++_searchEpoch;
    bool current() => epoch == _searchEpoch && mounted;
    setState(() {
      _running = true;
      _error = null;
      _status = tr('looking_up', [label]);
      _options = const [];
      _stats = null;
    });
    try {
      final place = await Geocoder(_get).find(label);
      if (!current()) return;
      if (place == null) {
        setState(() {
          _running = false;
          _error = tr('cannot_find', [label]);
        });
        unawaited(_notifyFinished(const []));
        return;
      }
      setState(() => _status = tr('finding_fares', [place.label]));
      final engine = Engine(
        airports: _airports!,
        get: _get,
        post: _post,
        disk: _disk,
        onProgress: (stage) {
          if (current()) setState(() => _status = stage);
        },
        web: _webLodging,
        network: _network,
      );
      var intent = parseIntent(_where.text);
      // Se l'utente ha messo una chiave, il modello rilegge la frase e
      // riempie quello che il parser locale non capisce (aggettivi, "dove
      // si mangia bene", citta' scritte in italiano...).
      if (_ai.ready) {
        setState(() => _status = tr('asking_model', [_where.text.trim()]));
        try {
          final ai = AiInterpreter(post: _post, config: _ai);
          final all = _catalog!.where();
          final understood = await ai.interpret(_where.text, catalog: all);
          intent = mergeIntent(intent, understood, _where.text);
        } catch (error) {
          // il modello e' un lusso, non un requisito: si va avanti col locale
        }
        if (!current()) return;
      }
      var destinations = _catalog!.where(
        countries: intent.countries,
        airports: intent.airports,
      );
      // Se la città nominata non esiste fra gli aeroporti, non si butta via
      // tutto: restano i paesi (es. "Lubiana" -> tutta la Slovenia).
      if (destinations.isEmpty && intent.airports.isNotEmpty) {
        destinations = _catalog!.where(countries: intent.countries);
      }
      if (destinations.isEmpty) {
        setState(() {
          _running = false;
          _status = '';
          _error = tr('unknown_place', [_where.text.trim()]);
        });
        unawaited(_notifyFinished(const []));
        return;
      }
      if (intent.nightsMin != null) {
        _nights = RangeValues(
          intent.nightsMin!.toDouble().clamp(1, 7),
          (intent.nightsMax ?? intent.nightsMin!).toDouble().clamp(1, 7),
        );
      }
      final monthWindow = _windowForMonths(intent.months);
      if (monthWindow != null) {
        _from = monthWindow.$1;
        _to = monthWindow.$2;
      }
      final budget = intent.maxTotal;
      setState(() => _status = '${intent.summary} · ${tr('stats_towns', [destinations.length])}');
      final result = await engine.search(Query(
        homeLabel: place.label,
        lat: place.lat,
        lon: place.lon,
        destinations: destinations,
        windowStart: _from,
        windowEnd: _to,
        nightsMin: _nights.start.round(),
        nightsMax: _nights.end.round(),
        lodging: _lodging,
        adults: _adults,
        budgetTotal: (budget != null && budget > 0) ? budget : null,
        comfort: _rich,
        maxHotelLookups: 10,
        top: 12,
      ));
      if (!current()) return;
      setState(() {
        _options = result.options;
        _stats = result.stats;
        _status = '';
        _running = false;
        _error = _options.isEmpty
            ? (result.stats.notes.isEmpty ? tr('nothing') : result.stats.notes.last)
            : null;
      });
      await _notifyFinished(result.options);
    } catch (error) {
      if (!current()) return;
      setState(() {
        _running = false;
        _status = '';
        _error = tr('search_failed', [error]);
      });
      await _notifyFinished(const []);
    }
  }

  /// A ricerca finita: se l'app e' in secondo piano, avvisa con una notifica.
  Future<void> _notifyFinished(List<TripOption> options) async {
    if (_inForeground) return;
    final best = options.isEmpty ? null : options.first;
    final message = searchFinishedMessage(
      city: best?.destination.city,
      total: best?.total,
    );
    await _notifier.notify(title: message.title, body: message.body);
  }

  /// "a gennaio" o "estate" -> finestra di date: dal primo giorno del mese
  /// all'ultimo dell'ultimo mese chiesto, saltando all'anno prossimo se
  /// quel mese e' gia' passato.
  (DateTime, DateTime)? _windowForMonths(List<int> months) {
    if (months.isEmpty) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime occurrence(int month) {
      final thisYear = DateTime(today.year, month, 1);
      return thisYear.isBefore(today) ? DateTime(today.year + 1, month, 1) : thisYear;
    }
    final sorted = [...months]..sort();
    final first = occurrence(sorted.first);
    var last = DateTime(first.year, sorted.last + 1, 0); // ultimo giorno del mese
    if (last.isBefore(first)) last = DateTime(first.year + 1, sorted.last + 1, 0);
    final to = last.isBefore(first.add(const Duration(days: 7)))
        ? first.add(const Duration(days: 30))
        : last;
    return (first, to);
  }

  /// Chiave del modello: sta in SharedPreferences sul telefono, non nel codice.
  Future<void> _aiDialog() async {
    final keyField = TextEditingController(text: _ai.key);
    final modelField = TextEditingController(text: _ai.model.isEmpty ? AiConfig.defaultModel : _ai.model);
    final urlField = TextEditingController(text: _ai.baseUrl.isEmpty ? AiConfig.defaultBaseUrl : _ai.baseUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel,
        surfaceTintColor: Colors.transparent,
        scrollable: true,
        title: Text(tr('ai_title'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _text)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('ai_help'), style: TextStyle(fontSize: 12.5, color: _muted(0.8))),
            const SizedBox(height: 12),
            TextField(
              controller: keyField,
              obscureText: true,
              style: const TextStyle(color: _text),
              decoration: InputDecoration(labelText: tr('api_key')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: modelField,
              style: const TextStyle(color: _text),
              decoration: InputDecoration(labelText: tr('model')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: urlField,
              style: const TextStyle(color: _text),
              decoration: InputDecoration(labelText: tr('base_url')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('cancel'), style: const TextStyle(color: _teal)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _teal, foregroundColor: _ink),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    _ai = AiConfig(
      key: keyField.text.trim(),
      model: modelField.text.trim(),
      baseUrl: urlField.text.trim(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tripscout-ai', jsonEncode(_ai.toJson()));
    if (mounted) setState(() {});
  }

  Future<void> _settingsDialog() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget option(String value, String label, String keyName) => ListTile(
                key: Key(keyName),
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                leading: Icon(
                  _langChoice == value ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: _langChoice == value ? _teal : _muted(0.7),
                  size: 20,
                ),
                title: Text(label, style: const TextStyle(color: _text, fontSize: 14)),
                onTap: () {
                  _applyLanguage(value);
                  setSheetState(() {});
                },
              );
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
            child: Container(
              decoration: const BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 10, bottom: 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _muted(0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
                        child: Text(tr('settings'),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _text)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
                        child: Text(tr('language'),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted(0.68))),
                      ),
                      option('system', tr('lang_system'), 'lang-system'),
                      option('it', tr('lang_it'), 'lang-it'),
                      option('en', tr('lang_en'), 'lang-en'),
                      const Divider(height: 18, thickness: 0.6),
                      ListTile(
                        key: const Key('open-ai'),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                        leading: const Icon(Icons.auto_awesome, color: _teal, size: 20),
                        title: Text(tr('ai_section'), style: const TextStyle(color: _text, fontSize: 14)),
                        trailing: Icon(Icons.chevron_right, color: _muted(0.7)),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _aiDialog();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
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
      messenger.showSnackBar(SnackBar(content: Text(tr('no_browser'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(width: 4, height: 22, color: _teal),
            const SizedBox(width: 10),
            const Text('Tripscout',
                style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3, fontSize: 20, color: _text)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('settings'),
            icon: const Icon(Icons.settings_outlined, size: 21, color: _text),
            onPressed: _settingsDialog,
          ),
        ],
      ),
      body: Stack(children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
          children: [
            _section(tr('leaving_from'), tr('leaving_hint')),
            TextField(
              controller: _home,
              textInputAction: TextInputAction.done,
              style: const TextStyle(color: _text, fontSize: 15),
            ),
            const SizedBox(height: 14),
            _section(tr('where_to'), tr('where_hint')),
            TextField(
              controller: _where,
              textInputAction: TextInputAction.done,
              style: const TextStyle(color: _text, fontSize: 15),
            ),
            const SizedBox(height: 14),
            _section(
              tr('when'),
              tr('when_hint', [
                _short(_from),
                _short(_to),
                _nights.start.round(),
                _nights.end.round(),
              ]),
            ),
            Row(children: [
              Expanded(
                child: _dateButton(
                  _from,
                  (picked) => setState(() {
                    _from = picked;
                    _to = picked.add(const Duration(days: 4));
                  }),
                  key: const Key('date-from'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dateButton(
                  _to,
                  (picked) => setState(() {
                    _to = picked.isBefore(_from) ? _from : picked;
                  }),
                  firstDate: _from,
                  key: const Key('date-to'),
                ),
              ),
            ]),
            RangeSlider(
              values: _nights,
              min: 1,
              max: 7,
              divisions: 6,
              activeColor: _teal,
              inactiveColor: _track,
              labels: RangeLabels('${_nights.start.round()}', '${_nights.end.round()}'),
              onChanged: (values) => setState(() => _nights = values),
            ),
            _section(tr('sleep_in'), tr('sleep_hint')),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final kind in const ['any', 'hostel', 'hotel', 'apartment']) _lodgingChip(kind),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _teal.withValues(alpha: 0.65)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('rich'),
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _text)),
                        const SizedBox(height: 2),
                        Text(tr('rich_hint'), style: TextStyle(fontSize: 11.5, color: _muted(0.68))),
                      ],
                    ),
                  ),
                  Switch(
                    value: _rich,
                    onChanged: (value) => setState(() => _rich = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _adults,
              dropdownColor: _panel,
              iconEnabledColor: _teal,
              style: const TextStyle(color: _text, fontSize: 15),
              decoration: InputDecoration(labelText: tr('people')),
              items: [
                for (var i = 1; i <= 4; i++)
                  DropdownMenuItem(value: i, child: Text('$i', style: const TextStyle(color: _text))),
              ],
              onChanged: (value) => setState(() => _adults = value ?? 1),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _running ? null : _run,
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: _ink,
                disabledBackgroundColor: _teal.withValues(alpha: 0.4),
                disabledForegroundColor: _ink.withValues(alpha: 0.75),
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(_running ? tr('searching') : tr('find')),
            ),
            if (_running || _status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_running)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: const LinearProgressIndicator(
                          minHeight: 3,
                          backgroundColor: _track,
                          color: _teal,
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (_running) const _ThinkingDots(),
                      if (!_running)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: _teal),
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_status, style: TextStyle(fontSize: 12, color: _muted(0.72))),
                      ),
                    ]),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _panel,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _teal.withValues(alpha: 0.4)),
                  ),
                  child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: _text)),
                ),
              ),
            if (_stats != null) _statsLine(_stats!),
            if (_options.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Text(tr('one_per_city'), style: const TextStyle(fontSize: 12.5, color: _text)),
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
        // Il browserino invisibile che apre Booking e Airbnb: due pixel in un
        // angolo, trasparente, non prende tocchi. Serve solo a far girare il
        // Javascript di quei siti, che da linea di comando non rispondono.
        if (_web != null)
          Positioned(
            // Fuori dallo schermo, non trasparente: su Android una WebView
            // sotto Opacity si disegna lo stesso e coprirebbe l'app.
            left: -1300,
            top: 0,
            width: 1280,
            height: 1800,
            child: IgnorePointer(child: WebViewWidget(controller: _web!)),
          ),
      ]),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _text)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hint,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 11.5, color: _muted(0.68)),
              ),
            ),
          ],
        ),
      );

  Widget _lodgingChip(String kind) {
    final selected = _lodging.contains(kind);
    return FilterChip(
      label: Text(
        tr(kind),
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: selected ? _ink : _text,
        ),
      ),
      selected: selected,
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
      backgroundColor: _panel,
      selectedColor: _teal,
      checkmarkColor: _ink,
      showCheckmark: false,
      side: BorderSide(color: selected ? _teal : _teal.withValues(alpha: 0.65)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  Widget _dateButton(
    DateTime value,
    void Function(DateTime) onPicked, {
    DateTime? firstDate,
    Key? key,
  }) =>
      OutlinedButton(
        key: key,
        onPressed: () async {
          final now = DateTime.now();
          final first = firstDate ?? DateTime(now.year, now.month, now.day);
          final initial = value.isBefore(first) ? first : value;
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: first,
            lastDate: now.add(const Duration(days: 400)),
            builder: (context, child) => Theme(
              data: Theme.of(context).copyWith(
                datePickerTheme: DatePickerThemeData(
                  backgroundColor: _panel,
                  surfaceTintColor: Colors.transparent,
                  headerBackgroundColor: _teal,
                  headerForegroundColor: _ink,
                  todayBorder: const BorderSide(color: _teal),
                  dayForegroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected) ? _ink : _text),
                  dayBackgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected) ? _teal : Colors.transparent),
                ),
                textButtonTheme: TextButtonThemeData(
                  style: TextButton.styleFrom(foregroundColor: _teal),
                ),
              ),
              child: child!,
            ),
          );
          if (picked != null) onPicked(picked);
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: _panel,
          foregroundColor: _text,
          minimumSize: const Size.fromHeight(42),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          side: BorderSide(color: _teal.withValues(alpha: 0.65)),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        child: Text(_short(value)),
      );

  Widget _statsLine(SearchStats stats) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text(
          [
            tr('stats_candidates', [stats.candidates]),
            tr('stats_fares', [stats.fareRequests]),
            tr('stats_real', [stats.googleChecks, stats.googleWins]),
            tr('stats_gaps', [stats.googleGaps]),
            tr('stats_hotels', [stats.hotelRequests]),
            tr('stats_cached', [stats.cacheHits]),
            tr('stats_web', [stats.webCalls, stats.webStays]),
            tr('stats_seconds', [(stats.elapsed.inMilliseconds / 1000).toStringAsFixed(0)]),
            if (stats.hotelBlocked > 0) tr('stats_throttled', [stats.hotelBlocked]),
          ].join(' · '),
          style: TextStyle(fontSize: 11, color: _muted(0.68)),
        ),
      );

  Widget _optionCard(TripOption option) => Card(
        margin: const EdgeInsets.only(top: 10),
        color: _panel,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: _teal.withValues(alpha: 0.65)),
        ),
        child: InkWell(
          onTap: () => _showDetails(option),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(option.destination.city,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _text)),
                      const SizedBox(height: 3),
                      Text(
                        '${_dates(option)} · ${tr('from_airport', [option.originAirport])} · ${option.carrier}',
                        style: TextStyle(fontSize: 11.5, color: _muted(0.7)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('card_breakdown', [
                          option.flight.toStringAsFixed(0),
                          option.stay.toStringAsFixed(0),
                          (option.access + option.transfer).toStringAsFixed(0),
                        ]),
                        style: TextStyle(fontSize: 11.5, color: _muted(0.7)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${option.total.toStringAsFixed(0)} €',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _sand),
                    ),
                    const SizedBox(height: 4),
                    Icon(Icons.chevron_right, color: _muted(0.7), size: 22),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  void _showDetails(TripOption option) {
    final portal = booking.stayPortal(
      option.stayKind,
      option.stayName,
      option.destination.city,
      option.depart,
      option.ret,
      _adults,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9),
        child: Container(
          decoration: const BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(top: 10, bottom: 4),
                      decoration: BoxDecoration(
                        color: _muted(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('details'),
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _muted(0.68))),
                      ),
                      IconButton(
                        tooltip: tr('close'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close, color: _muted(0.75), size: 20),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(option.destination.city,
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _text)),
                            const SizedBox(height: 4),
                            Text(
                              '${_dates(option)} · ${tr('nights_word', [option.nights])}',
                              style: TextStyle(fontSize: 12.5, color: _muted(0.72)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${tr('from_airport', [option.originAirport])} · ${option.carrier}',
                              style: TextStyle(fontSize: 12, color: _muted(0.68)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(tr('total'), style: TextStyle(fontSize: 11.5, color: _muted(0.68))),
                          Text(
                            '${option.total.toStringAsFixed(0)} €',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: _sand,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (option.twoOneWays) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _sand.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _sand.withValues(alpha: 0.55)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('two_one_way'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _sand)),
                          const SizedBox(height: 3),
                          Text(tr('two_one_way_note'),
                              style: TextStyle(fontSize: 11.5, color: _text.withValues(alpha: 0.85))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _infoRow(
                    tr('departure_airport'),
                    option.originCity.isEmpty ? option.originAirport : '${option.originAirport} · ${option.originCity}',
                  ),
                  _infoRow(tr('carrier'), option.carrier),
                  _infoRow(tr('stay_label'), '${option.stayName} · ${tr(option.stayKind)}'),
                  if (option.carrierHint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(option.carrierHint!, style: const TextStyle(fontSize: 12, color: _teal)),
                    ),
                  const SizedBox(height: 14),
                  _timesBlock(option),
                  const SizedBox(height: 14),
                  Text(tr('breakdown'),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _text)),
                  const SizedBox(height: 4),
                  _costRow(tr('flight_cost'), option.flight),
                  _costRow(tr('stay_cost', [option.stayName]), option.stay),
                  _costRow(tr('access_cost'), option.access),
                  _costRow(tr('transfer_cost'), option.transfer),
                  const Divider(height: 16, thickness: 0.6),
                  _costRow(tr('total_label'), option.total, bold: true, color: _sand),
                  if (option.staySource != 'google')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(tr('stay_source', [option.staySource]),
                          style: TextStyle(fontSize: 11.5, color: _muted(0.7))),
                    ),
                  const SizedBox(height: 16),
                  _bookingButton(
                    icon: Icons.flight_takeoff,
                    label: tr('book_flight'),
                    onTap: () => _open(booking.flightLink(
                        option.originAirport, option.destination.airports.first, option.depart, option.ret)),
                    primary: true,
                  ),
                  const SizedBox(height: 8),
                  _bookingButton(
                    icon: Icons.hotel,
                    label: tr('book_stay'),
                    onTap: () => _open(portal.url),
                    primary: true,
                  ),
                  const SizedBox(height: 8),
                  _bookingButton(
                    icon: Icons.directions_transit,
                    label: tr('home_airport'),
                    onTap: () => _transferChooser(
                      title: tr('home_airport'),
                      from: _home.text.trim(),
                      to: option.originCity.isEmpty ? option.originAirport : option.originCity,
                      date: option.depart,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _bookingButton(
                    icon: Icons.location_city,
                    label: tr('airport_town'),
                    onTap: () => _transferChooser(
                      title: tr('airport_town'),
                      from: '${option.destination.city} airport',
                      to: option.destination.city,
                      date: option.depart,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(label, style: TextStyle(fontSize: 12, color: _muted(0.68))),
            ),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 13, color: _text))),
          ],
        ),
      );

  Widget _costRow(String label, double value, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                  color: bold ? _text : _muted(0.78),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${value.toStringAsFixed(0)} €',
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: color ?? _text,
              ),
            ),
          ],
        ),
      );

  Widget _timesBlock(TripOption option) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('times'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _text)),
          const SizedBox(height: 6),
          _legBlock(tr('outbound'), _short(option.depart), option.outbound),
          const SizedBox(height: 6),
          _legBlock(tr('inbound'), _short(option.ret), option.inbound),
          const SizedBox(height: 8),
          _infoRow(
            tr('home_airport'),
            tr('travel_estimate', [minutesText(rideMinutes(option.accessEstimateKm))]),
          ),
          _infoRow(
            tr('airport_town'),
            tr('travel_estimate', [minutesText(rideMinutes(option.transferEstimateKm))]),
          ),
        ],
      );

  Widget _legBlock(String label, String day, FlightTimes times) {
    final unknown = tr('time_unknown');
    final extra = <String>[];
    final duration = times.durationMinutes;
    if (duration != null && duration > 0) extra.add(minutesText(duration));
    final stops = times.stops;
    if (stops != null) {
      extra.add(stops == 0
          ? tr('direct')
          : stops == 1
              ? tr('one_stop')
              : tr('stops', [stops]));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label · $day',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _text)),
        const SizedBox(height: 2),
        Text(
          '${tr('depart_word')}: ${times.departTime ?? unknown} · '
          '${tr('arrive_word')}: ${times.arriveTime ?? unknown}',
          style: TextStyle(fontSize: 12.5, color: _muted(0.82)),
        ),
        if (extra.isNotEmpty)
          Text(extra.join(' · '), style: TextStyle(fontSize: 12, color: _muted(0.72))),
      ],
    );
  }

  void _transferChooser({
    required String title,
    required String from,
    required String to,
    required DateTime date,
  }) {
    final choices = booking.transferOptions(from: from, to: to, date: date);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _muted(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _text)),
                const SizedBox(height: 2),
                Text('$from – $to · ${_short(date)}',
                    style: TextStyle(fontSize: 12, color: _muted(0.7))),
                const SizedBox(height: 10),
                Text(tr('ticket_choice'), style: TextStyle(fontSize: 12, color: _muted(0.68))),
                const SizedBox(height: 4),
                for (final choice in choices)
                  ListTile(
                    key: Key('transfer-${choice.mode}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      choice.mode == 'train' ? Icons.train : Icons.directions_bus,
                      color: _teal,
                      size: 22,
                    ),
                    title: Text(
                      tr(choice.mode == 'train' ? 'by_train' : 'by_bus'),
                      style: const TextStyle(color: _text, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(choice.label,
                        style: TextStyle(color: _muted(0.7), fontSize: 11.5)),
                    trailing: Icon(Icons.open_in_new, color: _muted(0.7), size: 18),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _open(choice.url);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookingButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    if (primary) {
      return FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: _teal,
          foregroundColor: _ink,
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: _teal,
        backgroundColor: _ink.withValues(alpha: 0.35),
        minimumSize: const Size.fromHeight(46),
        side: BorderSide(color: _teal.withValues(alpha: 0.65)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _dates(TripOption option) => '${_short(option.depart)} – ${_short(option.ret)}';

  static String _short(DateTime day) {
    final months = tr('months').split(',');
    return '${day.day} ${months[day.month - 1]}';
  }
}

/// La WebView travestita da WebScraper: apre la pagina, aspetta che il
/// Javascript del sito abbia disegnato le schede, poi le legge.
class WebViewScraper implements WebScraper {
  WebViewScraper(this.controller) {
    controller.setNavigationDelegate(NavigationDelegate(
      onPageFinished: (_) {
        final load = _load;
        if (load != null && !load.isCompleted) load.complete();
      },
    ));
  }

  final WebViewController controller;
  Completer<void>? _load;

  /// Una richiesta alla volta: c'e' una WebView sola.
  Future<void> _queue = Future<void>.value();

  @override
  Future<String> scrape(String url, String js) {
    final result = _queue.then((_) => _scrape(url, js));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<String> _scrape(String url, String js) async {
    final load = Completer<void>();
    _load = load;
    try {
      await controller.loadRequest(Uri.parse(url));
    } catch (_) {
      return '';
    }
    await load.future.timeout(const Duration(seconds: 45), onTimeout: () {});
    for (var attempt = 0; attempt < 25; attempt++) {
      await Future<void>.delayed(Duration(milliseconds: attempt == 0 ? 1200 : 1000));
      try {
        final raw = await controller.runJavaScriptReturningResult(js);
        var text = '$raw';
        final decoded = jsonDecode(text);
        if (decoded is String) text = decoded;
        if (text.length > 4 && text != '[]') return text;
      } catch (_) {
        // pagina non ancora pronta, si riprova
      }
    }
    return '';
  }
}

/// I tre puntini che saltellano mentre l'app cerca: piccolo, ma dice
/// "sto lavorando" anche nei secondi in cui non arriva nessuna riga nuova.
class _ThinkingDots extends StatefulWidget {
  const _ThinkingDots();

  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value * 3;
        final weights = List<double>.generate(3, (i) {
          final wave = (t - i).abs();
          return wave < 1 ? 1.0 - wave * 0.75 : 0.35;
        });
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final opacity in weights)
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _teal.withValues(alpha: opacity),
                ),
              ),
          ],
        );
      },
    );
  }
}
