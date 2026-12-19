import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'core/ai.dart';
import 'core/cache.dart';
import 'core/catalog.dart';
import 'core/engine.dart';
import 'core/geo.dart';
import 'core/hotels.dart';
import 'core/intent.dart';
import 'core/links.dart' as booking;
import 'core/notifier.dart';
import 'core/network.dart';
import 'core/place.dart';
import 'core/web_lodging.dart';
import 'ui/board_widgets.dart';
import 'ui/format.dart';
import 'ui/spacing.dart';
import 'ui/strings.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TripscoutApp());
}

class TripscoutApp extends StatefulWidget {
  const TripscoutApp({
    super.key,
    this.initialOptions = const [],
    this.notifier,
  });

  /// Solo per i test: carte gia' pronte senza passare dalla rete.
  final List<TripOption> initialOptions;

  /// Solo per i test: un no-op al posto delle notifiche vere.
  final SearchNotifier? notifier;

  @override
  State<TripscoutApp> createState() => _TripscoutAppState();
}

class _TripscoutAppState extends State<TripscoutApp> {
  String _themeChoice = 'system';

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('tripscout-theme');
      if (saved != null && saved != _themeChoice && mounted) {
        setState(() => _themeChoice = saved);
      }
    } catch (_) {
      // senza preferenze resta il tema del telefono
    }
  }

  void _setThemeChoice(String choice) {
    setState(() => _themeChoice = choice);
    unawaited(_saveTheme(choice));
  }

  Future<void> _saveTheme(String choice) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tripscout-theme', choice);
    } catch (_) {
      // la scelta vale per questa sessione
    }
  }

  ThemeMode get _themeMode => switch (_themeChoice) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tripscout',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: _themeMode,
      locale: Locale(lang),
      supportedLocales: const [Locale('it'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SearchPage(
        initialOptions: widget.initialOptions,
        notifier: widget.notifier,
        themeChoice: _themeChoice,
        onThemeChanged: _setThemeChoice,
        onLanguageChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }
}

enum _Phase { home, searching, results, empty, error }

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    this.initialOptions = const [],
    this.notifier,
    this.themeChoice = 'system',
    this.onThemeChanged,
    this.onLanguageChanged,
  });

  final List<TripOption> initialOptions;
  final SearchNotifier? notifier;
  final String themeChoice;
  final ValueChanged<String>? onThemeChanged;
  final VoidCallback? onLanguageChanged;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with WidgetsBindingObserver {
  final _home = TextEditingController(text: 'Prato');
  late final _where = TextEditingController(text: tr('where_default'));
  RangeValues _nights = const RangeValues(4, 4);
  late DateTime _from;
  late DateTime _to;
  Set<String> _lodging = {'any'};
  AiConfig _ai = const AiConfig();
  bool _aiEnabled = true;
  WebViewController? _web;
  WebViewScraper? _scraper;
  WebLodging? _webLodging;
  int _adults = 1;
  bool _rich = false;
  bool _inForeground = true;
  int _searchEpoch = 0;
  late final SearchNotifier _notifier = widget.notifier ?? LocalNotifier();
  String _langChoice = 'system';

  _Phase _phase = _Phase.home;
  List<TripOption> _options = const [];
  List<TripOption> _lastGood = const [];
  DateTime? _boardAt;
  String? _errorTitle;
  String? _errorBody;

  // Stato della ricerca in corso.
  String _stage = '';
  List<String> _originCodes = const [];
  int _destCount = 0;
  String _progressCity = '';

  // Stato dell'ultima ricerca (per lo stato vuoto e le correzioni).
  TravelIntent? _lastIntent;
  double? _lastBudget;
  bool _dropBudget = false;
  bool _skipIntentWindow = false;

  /// Per le prove da riga di comando: `--dart-define=AUTO=Prato`.
  static const String _autoTown = String.fromEnvironment('AUTO');
  static const String _bakedKey = String.fromEnvironment('AI_KEY');

  AirportTable? _airports;
  DiskCache? _disk;
  DestinationCatalog? _catalog;
  RouteNetwork? _network;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _from = today.add(const Duration(days: 12));
    _to = _from.add(const Duration(days: 4));
    WidgetsBinding.instance.addObserver(this);
    unawaited(_notifier.prepare());
    if (widget.initialOptions.isNotEmpty) {
      _options = List<TripOption>.of(widget.initialOptions);
      _lastGood = List<TripOption>.of(widget.initialOptions);
      _boardAt = DateTime.now();
      _phase = _Phase.results;
    }
    try {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setUserAgent(
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        );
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
    _home.dispose();
    _where.dispose();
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
        _aiEnabled = prefs.getBool('tripscout-ai-enabled') ?? true;
      } else if (_bakedKey.isNotEmpty) {
        _ai = const AiConfig(
          key: _bakedKey,
          model: AiConfig.defaultModel,
          baseUrl: AiConfig.defaultBaseUrl,
        );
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
    final transfers = <String, double>{};
    for (final row in rows) {
      for (final code in (row['airports'] as List).cast<String>()) {
        transfers[code] = (row['transfer'] as num).toDouble();
      }
    }
    if (!mounted) return;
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
    widget.onLanguageChanged?.call();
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
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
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
        request.headers.set(
          'Cookie',
          'CONSENT=YES+cb.20240101-00-p0.en+FX+000; '
              'SOCS=CAESHAgBEhJnd3NfMjAyNDAxMDEtMF9SQzIaAmVuIAEaBgiA_LyaBg',
        );
        request.headers.set('Accept-Language', 'en-US,en;q=0.9');
        request.headers.set(
          'Accept',
          'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
        );
      }
      final response = await request.close();
      if (response.statusCode >= 400)
        throw StateError('HTTP ${response.statusCode}');
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _post(
    Uri url,
    String body,
    Map<String, String> headers,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(url);
      headers.forEach(request.headers.set);
      request.add(utf8.encode(body));
      final response = await request.close();
      if (response.statusCode >= 400)
        throw StateError('HTTP ${response.statusCode}');
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run() async {
    if (_airports == null) {
      _snack(tr('loading_airports'));
      return;
    }
    final label = _home.text.trim();
    if (label.isEmpty) {
      await _openHomeSlot(error: tr('need_town'));
      return;
    }
    final epoch = ++_searchEpoch;
    bool current() => epoch == _searchEpoch && mounted;
    setState(() {
      _phase = _Phase.searching;
      _stage = '';
      _originCodes = const [];
      _destCount = 0;
      _progressCity = '';
      _options = const [];
      _errorTitle = null;
      _errorBody = null;
    });
    try {
      final place = await Geocoder(_get).find(label);
      if (!current()) return;
      if (place == null) {
        setState(() {
          _phase = _Phase.error;
          _errorTitle = tr('error_place_title');
          _errorBody = tr('cannot_find', [label]);
        });
        unawaited(_notifyFinished(const []));
        return;
      }
      final engine = Engine(
        airports: _airports!,
        get: _get,
        post: _post,
        disk: _disk,
        onProgress: (stage) {
          if (current()) _onProgress(stage);
        },
        web: _webLodging,
        network: _network,
      );
      var intent = parseIntent(_where.text);
      if (_ai.ready && _aiEnabled) {
        if (current()) setState(() => _stage = 'asking');
        try {
          final ai = AiInterpreter(post: _post, config: _ai);
          final all = _catalog!.where();
          final understood = await ai.interpret(_where.text, catalog: all);
          intent = mergeIntent(intent, understood, _where.text);
        } catch (_) {
          // il modello e' un lusso, non un requisito: si va avanti col locale
        }
        if (!current()) return;
      }
      var destinations = _catalog!.where(
        countries: intent.countries,
        airports: intent.airports,
      );
      if (destinations.isEmpty && intent.airports.isNotEmpty) {
        destinations = _catalog!.where(countries: intent.countries);
      }
      if (destinations.isEmpty) {
        setState(() {
          _phase = _Phase.error;
          _errorTitle = tr('error_place_title');
          _errorBody = tr('unknown_place', [_where.text.trim()]);
        });
        unawaited(_notifyFinished(const []));
        return;
      }
      if (current()) setState(() => _destCount = destinations.length);
      if (intent.nightsMin != null && !_skipIntentWindow) {
        _nights = RangeValues(
          intent.nightsMin!.toDouble().clamp(1, 7),
          (intent.nightsMax ?? intent.nightsMin!).toDouble().clamp(1, 7),
        );
      }
      if (!_skipIntentWindow) {
        final monthWindow = _windowForMonths(intent.months);
        if (monthWindow != null) {
          _from = monthWindow.$1;
          _to = monthWindow.$2;
        }
      }
      final budget = _dropBudget ? null : intent.maxTotal;
      final effectiveBudget = (budget != null && budget > 0) ? budget : null;
      _lastIntent = intent;
      _lastBudget = effectiveBudget;
      if (current()) setState(() => _stage = 'fares');
      final result = await engine.search(
        Query(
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
          budgetTotal: effectiveBudget,
          comfort: _rich,
          maxHotelLookups: 10,
          top: 12,
        ),
      );
      if (!current()) return;
      final finished = DateTime.now();
      if (result.options.isEmpty) {
        final noSource = result.stats.notes.any(
          (n) => n.contains('no fare source'),
        );
        setState(() {
          _progressCity = '';
          if (result.origins.isNotEmpty) {
            _originCodes = [for (final o in result.origins) o.airport.iata];
          }
          if (noSource) {
            _phase = _Phase.error;
            _errorTitle = tr('error_no_source_title');
            _errorBody = tr('error_no_source_body');
          } else {
            _phase = _Phase.empty;
          }
        });
        unawaited(_notifyFinished(const []));
        return;
      }
      setState(() {
        _options = result.options;
        _lastGood = result.options;
        _boardAt = finished;
        if (result.origins.isNotEmpty) {
          _originCodes = [for (final o in result.origins) o.airport.iata];
        }
        _progressCity = '';
        _phase = _Phase.results;
      });
      unawaited(_notifyFinished(result.options));
    } catch (_) {
      if (!current()) return;
      setState(() {
        _phase = _Phase.error;
        _progressCity = '';
        _errorTitle = tr('error_title');
        _errorBody = tr('error_body');
      });
      unawaited(_notifyFinished(const []));
    }
  }

  void _onProgress(String stage) {
    if (!mounted) return;
    setState(() {
      _stage = stage;
      if (stage.startsWith('airports:')) {
        final raw = stage.substring('airports:'.length).trim();
        _originCodes = raw
            .split('·')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
      } else if (stage.startsWith('rooms ') ||
          stage.startsWith('Booking & Airbnb')) {
        final index = stage.lastIndexOf('·');
        if (index >= 0) _progressCity = stage.substring(index + 1).trim();
      }
    });
  }

  void _cancelSearch() {
    _searchEpoch++;
    setState(() {
      _phase = _Phase.home;
      _stage = '';
      _progressCity = '';
    });
  }

  void _goHome() {
    FocusScope.of(context).unfocus();
    setState(() => _phase = _Phase.home);
  }

  Future<void> _notifyFinished(List<TripOption> options) async {
    if (_inForeground) return;
    final best = options.isEmpty ? null : options.first;
    final message = searchFinishedMessage(
      city: best?.destination.city,
      total: best?.total,
    );
    await _notifier.notify(title: message.title, body: message.body);
  }

  (DateTime, DateTime)? _windowForMonths(List<int> months) {
    if (months.isEmpty) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime occurrence(int month) {
      final thisYear = DateTime(today.year, month, 1);
      return thisYear.isBefore(today)
          ? DateTime(today.year + 1, month, 1)
          : thisYear;
    }

    final sorted = [...months]..sort();
    final first = occurrence(sorted.first);
    var last = DateTime(first.year, sorted.last + 1, 0);
    if (last.isBefore(first))
      last = DateTime(first.year + 1, sorted.last + 1, 0);
    final to = last.isBefore(first.add(const Duration(days: 7)))
        ? first.add(const Duration(days: 30))
        : last;
    return (first, to);
  }

  Future<void> _saveAiConfig(AiConfig config) async {
    _ai = config;
    _aiEnabled = config.ready;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tripscout-ai', jsonEncode(config.toJson()));
      await prefs.setBool('tripscout-ai-enabled', _aiEnabled);
    } catch (_) {
      // la configurazione vale per questa sessione
    }
    if (mounted) setState(() {});
  }

  Future<void> _setAiEnabled(bool value) async {
    _aiEnabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('tripscout-ai-enabled', value);
    } catch (_) {
      // vale per questa sessione
    }
    if (mounted) setState(() {});
  }

  /// Chiave del modello: sta in SharedPreferences sul telefono, non nel codice.
  Future<void> _aiDialog() async {
    final keyField = TextEditingController(text: _ai.key);
    final modelField = TextEditingController(
      text: _ai.model.isEmpty ? AiConfig.defaultModel : _ai.model,
    );
    final urlField = TextEditingController(
      text: _ai.baseUrl.isEmpty ? AiConfig.defaultBaseUrl : _ai.baseUrl,
    );
    final colors = AppColors.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(
          tr('ai_title'),
          style: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('ai_help'),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                height: 1.45,
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('ai-dialog-key'),
              controller: keyField,
              obscureText: true,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: colors.onSurface,
              ),
              decoration: InputDecoration(labelText: tr('api_key')),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('ai-dialog-model'),
              controller: modelField,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: colors.onSurface,
              ),
              decoration: InputDecoration(labelText: tr('model')),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('ai-dialog-url'),
              controller: urlField,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: colors.onSurface,
              ),
              decoration: InputDecoration(labelText: tr('base_url')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            key: const Key('ai-dialog-save'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (saved != true) {
      keyField.dispose();
      modelField.dispose();
      urlField.dispose();
      return;
    }
    final config = AiConfig(
      key: keyField.text.trim(),
      model: modelField.text.trim(),
      baseUrl: urlField.text.trim(),
    );
    keyField.dispose();
    modelField.dispose();
    urlField.dispose();
    await _saveAiConfig(config);
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _SettingsSheet(
        langChoice: _langChoice,
        themeChoice: widget.themeChoice,
        ai: _ai,
        aiEnabled: _aiEnabled,
        onLanguage: (value) => _applyLanguage(value),
        onTheme: (value) => widget.onThemeChanged?.call(value),
        onSaveAi: _saveAiConfig,
        onAiEnabled: _setAiEnabled,
        onAdvanced: () {
          Navigator.of(sheetContext).pop();
          _aiDialog();
        },
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      messenger.showSnackBar(SnackBar(content: Text(tr('no_browser'))));
    }
  }

  // ---------------------------------------------------------------- sheets

  Widget _sheetShell(
    BuildContext sheetContext, {
    required String title,
    required Widget child,
    bool showHandle = false,
  }) {
    final colors = AppColors.of(sheetContext);
    final media = MediaQuery.of(sheetContext);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            screenMargin,
            0,
            screenMargin,
            s24 + media.viewPadding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showHandle) ...[
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: s12),
                    decoration: BoxDecoration(
                      color: colors.outline,
                      borderRadius: BorderRadius.circular(rFull),
                    ),
                  ),
                ),
              ],
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Fraunces',
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: s16),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openHomeSlot({String? error}) async {
    final controller = TextEditingController(text: _home.text);
    String? localError = error;
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          void done() {
            final text = controller.text.trim();
            if (text.isEmpty) {
              setSheet(() => localError = tr('need_town'));
              return;
            }
            setState(() => _home.text = text);
            Navigator.of(sheetContext).pop();
          }

          return _sheetShell(
            sheetContext,
            title: tr('leaving_from'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('home-field'),
                  controller: controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => done(),
                  decoration: InputDecoration(
                    hintText: tr('leaving_from'),
                    errorText: localError,
                  ),
                ),
                const SizedBox(height: s16),
                BoardButton(
                  key: const Key('slot-done'),
                  label: tr('done'),
                  onPressed: done,
                ),
              ],
            ),
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _openWhereSlot() async {
    final controller = TextEditingController(text: _where.text);
    String? localError;
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          void done() {
            final text = controller.text.trim();
            if (text.isEmpty) {
              setSheet(() => localError = tr('need_where'));
              return;
            }
            setState(() {
              _where.text = text;
              _dropBudget = false;
              _skipIntentWindow = false;
            });
            Navigator.of(sheetContext).pop();
          }

          Widget example(String text, {bool last = false}) => SuggestRow(
            title: text,
            onTap: () {
              controller.text = text;
              setSheet(() => localError = null);
            },
            showBottomBorder: last,
          );

          return _sheetShell(
            sheetContext,
            title: tr('slot_where_title'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('where-field'),
                  controller: controller,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => done(),
                  decoration: InputDecoration(
                    hintText: tr('where_default'),
                    errorText: localError,
                  ),
                ),
                const SizedBox(height: s8),
                Text(
                  tr('slot_where_hint'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    color: AppColors.of(context).onSurfaceFaint,
                  ),
                ),
                const SizedBox(height: s8),
                example(tr('example_sea')),
                example(tr('example_barcelona')),
                example(tr('preset_europe'), last: true),
                const SizedBox(height: s16),
                BoardButton(
                  key: const Key('slot-done'),
                  label: tr('done'),
                  onPressed: done,
                ),
              ],
            ),
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<DateTime?> _pickDate(BuildContext context, DateTime initial) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = today;
    final last = today.add(const Duration(days: 400));
    final init = initial.isBefore(first)
        ? first
        : (initial.isAfter(last) ? last : initial);
    return showDatePicker(
      context: context,
      initialDate: init,
      firstDate: first,
      lastDate: last,
    );
  }

  Future<void> _openWhenSlot() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var draftFrom = _from.isBefore(today) ? today : _from;
    var draftTo = _to.isBefore(draftFrom)
        ? draftFrom.add(const Duration(days: 4))
        : _to;
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          Widget dateField({
            required String label,
            required DateTime date,
            required Key key,
            required VoidCallback onTap,
          }) {
            final c = AppColors.of(context);
            return Semantics(
              button: true,
              label: '$label: ${dayMonth(date)}',
              child: InkWell(
                key: key,
                onTap: onTap,
                borderRadius: BorderRadius.circular(rM),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(rM),
                    border: Border.all(color: c.outline),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: c.onSurfaceMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dayMonth(date),
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: c.onSurface,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: c.onSurfaceMuted,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          Future<void> pickFrom() async {
            final picked = await _pickDate(context, draftFrom);
            if (picked == null) return;
            setSheet(() {
              draftFrom = picked;
              draftTo = picked.add(const Duration(days: 4));
            });
          }

          Future<void> pickTo() async {
            final picked = await _pickDate(context, draftTo);
            if (picked == null) return;
            setSheet(() {
              draftTo = picked;
              if (picked.isBefore(draftFrom)) {
                var start = picked.subtract(const Duration(days: 4));
                if (start.isBefore(today)) start = today;
                draftFrom = start;
              }
            });
          }

          void done() {
            setState(() {
              _from = draftFrom;
              _to = draftTo.isBefore(draftFrom)
                  ? draftFrom.add(const Duration(days: 4))
                  : draftTo;
              _skipIntentWindow = true;
            });
            Navigator.of(sheetContext).pop();
          }

          return _sheetShell(
            sheetContext,
            title: tr('when'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                dateField(
                  label: tr('when_start'),
                  date: draftFrom,
                  key: const Key('date-from'),
                  onTap: pickFrom,
                ),
                const SizedBox(height: s12),
                dateField(
                  label: tr('when_return'),
                  date: draftTo,
                  key: const Key('date-to'),
                  onTap: pickTo,
                ),
                const SizedBox(height: s12),
                Text(
                  tr('slot_when_note'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    height: 1.45,
                    color: colors.onSurfaceFaint,
                  ),
                ),
                const SizedBox(height: s16),
                BoardButton(
                  key: const Key('slot-done'),
                  label: tr('done'),
                  onPressed: done,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openNightsSlot() async {
    var draft = _nights;
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          final c = AppColors.of(context);
          final min = draft.start.round();
          final max = draft.end.round();
          final label = min == max
              ? nightsText(min)
              : tr('nights_word', ['$min–$max']);
          void done() {
            setState(() => _nights = draft);
            Navigator.of(sheetContext).pop();
          }

          return _sheetShell(
            sheetContext,
            title: tr('nights_sheet_title'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: c.onSurface,
                    fontFeatures: tabular,
                  ),
                ),
                RangeSlider(
                  key: const Key('nights-slider'),
                  values: draft,
                  min: 1,
                  max: 7,
                  divisions: 6,
                  activeColor: c.primary,
                  inactiveColor: c.outlineVariant,
                  labels: RangeLabels(
                    '${draft.start.round()}',
                    '${draft.end.round()}',
                  ),
                  onChanged: (values) => setSheet(() => draft = values),
                ),
                const SizedBox(height: s8),
                BoardButton(
                  key: const Key('slot-done'),
                  label: tr('done'),
                  onPressed: done,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openPeopleSlot() async {
    var draft = _adults;
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          final c = AppColors.of(context);
          void done() {
            setState(() => _adults = draft);
            Navigator.of(sheetContext).pop();
          }

          return _sheetShell(
            sheetContext,
            title: tr('people_sheet_title'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BoardIconButton(
                      key: const Key('people-minus'),
                      icon: Icons.remove_rounded,
                      label: tr('people'),
                      onTap: draft > 1 ? () => setSheet(() => draft--) : null,
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        '$draft',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: c.onSurface,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
                    BoardIconButton(
                      key: const Key('people-plus'),
                      icon: Icons.add_rounded,
                      label: tr('people'),
                      onTap: draft < 4 ? () => setSheet(() => draft++) : null,
                    ),
                  ],
                ),
                const SizedBox(height: s4),
                Text(
                  peopleText(draft),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: c.onSurfaceMuted,
                  ),
                ),
                const SizedBox(height: s16),
                BoardButton(
                  key: const Key('slot-done'),
                  label: tr('done'),
                  onPressed: done,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _applyIdea(TripOption option) async {
    setState(() {
      if (option.originCity.isNotEmpty) _home.text = option.originCity;
      _where.text = option.destination.city;
      _from = option.depart;
      _to = option.ret;
      final n = option.nights.clamp(1, 7).toDouble();
      _nights = RangeValues(n, n);
      _lodging = {
        if (const ['hostel', 'hotel', 'apartment'].contains(option.stayKind))
          option.stayKind
        else
          'any',
      };
      _skipIntentWindow = true;
      _dropBudget = false;
    });
    await _run();
  }

  // --------------------------------------------------------------- detail

  String _sourceName(String source) {
    switch (source.toLowerCase()) {
      case 'booking':
        return 'Booking';
      case 'airbnb':
        return 'Airbnb';
      case 'hostelworld':
        return 'Hostelworld';
      case 'google':
        return 'Google';
      default:
        return source;
    }
  }

  void _showDetails(TripOption option) {
    final colors = AppColors.of(context);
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
      barrierColor: colors.scrim.withValues(alpha: 0.55),
      builder: (sheetContext) => _detailSheet(sheetContext, option, portal),
    );
  }

  Widget _detailSheet(
    BuildContext sheetContext,
    TripOption option,
    ({String label, String url}) portal,
  ) {
    final colors = AppColors.of(sheetContext);
    final media = MediaQuery.of(sheetContext);
    final carrier = carrierOf(option);
    final clockText = clock(_boardAt ?? DateTime.now());
    final accessKm = option.accessKm > 0 ? option.accessKm.round() : null;
    final homeCity = option.originCity.isEmpty
        ? _home.text.trim()
        : option.originCity;
    final homeSub = accessKm == null
        ? '$homeCity – ${option.originAirport}'
        : tr('home_airport_sub', [homeCity, option.originAirport, accessKm]);
    final townSub = tr('airport_town_sub', [
      option.originAirport,
      option.destination.city,
      minutesText(rideMinutes(option.transferEstimateKm)),
    ]);
    final staySub = tr('stay_sub', [
      option.stayName,
      tr(option.stayKind),
      nightsText(option.nights),
    ]);
    final flightSub = tr('flight_sub', [carrier]);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.94),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceOverlay,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(rXl)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: s8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outline,
                    borderRadius: BorderRadius.circular(rFull),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  screenMargin,
                  s4,
                  screenMargin,
                  0,
                ),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Transform.translate(
                        offset: const Offset(-12, 0),
                        child: BoardIconButton(
                          key: const Key('detail-close'),
                          icon: Icons.arrow_back_rounded,
                          label: tr('close'),
                          onTap: () => Navigator.of(sheetContext).pop(),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          tr('details'),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.07,
                            color: colors.onSurfaceMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    screenMargin,
                    s4,
                    screenMargin,
                    s12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        option.destination.city,
                        style: TextStyle(
                          fontFamily: 'Fraunces',
                          fontSize: 32,
                          fontWeight: FontWeight.w600,
                          height: 1.05,
                          letterSpacing: 32 * -0.014,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: s4),
                      Text(
                        detailDates(option.depart, option.ret, option.nights),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: colors.onSurfaceMuted,
                        ),
                      ),
                      const SizedBox(height: s8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          PriceText(
                            amount: option.total,
                            fontSize: 48,
                            color: colors.price,
                          ),
                          const SizedBox(width: s8),
                          Flexible(
                            child: Text(
                              tr('all_in'),
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: colors.onSurfaceMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: s12),
                      Container(
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: colors.outlineVariant),
                          ),
                        ),
                        child: Column(
                          children: [
                            BreakdownRow(
                              label: tr('cost_flight'),
                              sub: flightSub,
                              extra: option.carrierHint,
                              amount: option.flight,
                            ),
                            BreakdownRow(
                              label: tr('cost_stay'),
                              sub: staySub,
                              amount: option.stay,
                            ),
                            BreakdownRow(
                              label: tr('cost_home_airport'),
                              sub: homeSub,
                              amount: option.access,
                            ),
                            BreakdownRow(
                              label: tr('cost_airport_town'),
                              sub: townSub,
                              amount: option.transfer,
                            ),
                            BreakdownRow(
                              label: tr('total'),
                              amount: option.total,
                              total: true,
                            ),
                          ],
                        ),
                      ),
                      if (option.twoOneWays) ...[
                        const SizedBox(height: s4),
                        NoteBanner(
                          title: tr('two_tickets_title'),
                          body: tr('two_tickets_body'),
                        ),
                      ],
                      if (option.staySource != 'google') ...[
                        const SizedBox(height: s8),
                        Text(
                          tr('stay_source', [
                            _sourceName(option.staySource),
                            clockText,
                          ]),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: colors.onSurfaceFaint,
                          ),
                        ),
                      ],
                      const SizedBox(height: s16),
                      _timesBlock(option),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  screenMargin,
                  s8,
                  screenMargin,
                  s24 + media.viewPadding.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BoardButton(
                      key: const Key('book-flight'),
                      icon: Icons.open_in_new_rounded,
                      label: tr('book_flight'),
                      onPressed: () => _open(
                        booking.flightLink(
                          option.originAirport,
                          option.destination.airports.first,
                          option.depart,
                          option.ret,
                        ),
                      ),
                    ),
                    const SizedBox(height: s8),
                    TonalButton(
                      key: const Key('book-stay'),
                      icon: Icons.open_in_new_rounded,
                      label: tr('book_stay'),
                      onPressed: () => _open(portal.url),
                    ),
                    const SizedBox(height: s8),
                    Row(
                      children: [
                        Expanded(
                          child: SmallButton(
                            key: const Key('transfer-home'),
                            label: tr('home_airport'),
                            onPressed: () => _transferChooser(
                              title: tr('home_airport'),
                              from: _home.text.trim(),
                              to: option.originCity.isEmpty
                                  ? option.originAirport
                                  : option.originCity,
                              date: option.depart,
                            ),
                          ),
                        ),
                        const SizedBox(width: s8),
                        Expanded(
                          child: SmallButton(
                            key: const Key('transfer-town'),
                            label: tr('airport_town'),
                            onPressed: () => _transferChooser(
                              title: tr('airport_town'),
                              from: '${option.destination.city} airport',
                              to: option.destination.city,
                              date: option.depart,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timesBlock(TripOption option) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('times'),
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: s8),
        _legBlock(tr('outbound'), dayMonth(option.depart), option.outbound),
        const SizedBox(height: s8),
        _legBlock(tr('inbound'), dayMonth(option.ret), option.inbound),
        const SizedBox(height: s8),
        _estimateRow(
          tr('home_airport'),
          tr('travel_estimate', [
            minutesText(rideMinutes(option.accessEstimateKm)),
          ]),
        ),
        _estimateRow(
          tr('airport_town'),
          tr('travel_estimate', [
            minutesText(rideMinutes(option.transferEstimateKm)),
          ]),
        ),
      ],
    );
  }

  Widget _estimateRow(String label, String value) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                color: colors.onSurfaceMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legBlock(String label, String day, FlightTimes times) {
    final colors = AppColors.of(context);
    final unknown = tr('time_unknown');
    final extra = <String>[];
    final duration = times.durationMinutes;
    if (duration != null && duration > 0) extra.add(minutesText(duration));
    final stops = times.stops;
    if (stops != null) {
      extra.add(
        stops == 0
            ? tr('direct')
            : stops == 1
            ? tr('one_stop')
            : tr('stops', [stops]),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label · $day',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: s2),
        Text(
          '${tr('depart_word')}: ${times.departTime ?? unknown} · '
          '${tr('arrive_word')}: ${times.arriveTime ?? unknown}',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12.5,
            color: colors.onSurfaceMuted,
            height: 1.35,
          ),
        ),
        if (extra.isNotEmpty)
          Text(
            extra.join(' · '),
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: colors.onSurfaceMuted,
            ),
          ),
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
    final colors = AppColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceOverlay,
      builder: (sheetContext) => _sheetShell(
        sheetContext,
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$from – $to · ${dayMonth(date)}',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(height: s12),
            Text(
              tr('ticket_choice'),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(height: s4),
            for (final choice in choices)
              SuggestRow(
                key: Key('transfer-${choice.mode}'),
                icon: choice.mode == 'train'
                    ? Icons.chevron_right_rounded
                    : Icons.chevron_right_rounded,
                title: tr(choice.mode == 'train' ? 'by_train' : 'by_bus'),
                sub: choice.label,
                showBottomBorder: choice.mode == choices.last.mode,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _open(choice.url);
                },
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- home

  String _summaryTitle() =>
      tr('summary_from', [_home.text.trim(), _where.text.trim()]);

  String _nightsShort() {
    final min = _nights.start.round();
    final max = _nights.end.round();
    return min == max ? nightsText(min) : tr('nights_word', ['$min–$max']);
  }

  String _summarySub({bool withBudget = false}) {
    final parts = [
      rangeShort(_from, _to),
      _nightsShort(),
      if (withBudget && _lastBudget != null)
        tr('under_budget', [_lastBudget!.round()])
      else
        peopleText(_adults),
    ];
    return parts.join(' · ');
  }

  (String, String) _longFromTo() {
    final same = _from.year == _to.year && _from.month == _to.month;
    if (same) return ('${_from.day}', '${_to.day} ${monthLong(_to.month)}');
    return (dayMonthLong(_from), dayMonthLong(_to));
  }

  Widget _sentence(BuildContext context) {
    final colors = AppColors.of(context);
    final style = Theme.of(
      context,
    ).textTheme.titleLarge!.copyWith(color: colors.onSurface);
    final helper = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceFaint,
      fontSize: 12.5,
    );
    WidgetSpan word(
      String keyValue,
      String text,
      VoidCallback onTap,
      Key key,
    ) => WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: SlotWord(
        key: key,
        text: text,
        style: style,
        semanticsLabel: tr('change_slot', [text]),
        onTap: onTap,
      ),
    );
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : motionFast,
      child: Column(
        key: ValueKey(
          '$_from-$_to-${_home.text}-${_where.text}-${_nights.start}-${_nights.end}',
        ),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(text: tr('sentence_home_prefix')),
                word(
                  'home',
                  _home.text.trim(),
                  _openHomeSlot,
                  const Key('slot-home'),
                ),
                const TextSpan(text: ',\n'),
                word(
                  'where',
                  _where.text.trim(),
                  _openWhereSlot,
                  const Key('slot-where'),
                ),
                const TextSpan(text: ',\n'),
                word(
                  'dates',
                  rangeShort(_from, _to),
                  _openWhenSlot,
                  const Key('slot-dates'),
                ),
                const TextSpan(text: ', '),
                word(
                  'nights',
                  _nightsShort(),
                  _openNightsSlot,
                  const Key('slot-nights'),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
          const SizedBox(height: s8),
          Text(tr('sentence_helper'), style: helper),
        ],
      ),
    );
  }

  Widget _prefRow(BuildContext context) {
    final colors = AppColors.of(context);
    const kinds = ['any', 'hostel', 'hotel', 'apartment'];
    return Wrap(
      spacing: 20,
      children: [
        for (final kind in kinds)
          Builder(
            builder: (context) {
              final selected = kind == 'any'
                  ? _lodging.contains('any')
                  : _lodging.contains(kind);
              final label = tr('sleep_$kind');
              return Semantics(
                selected: selected,
                button: true,
                label: label,
                child: InkWell(
                  key: Key('lodging-$kind'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _lodging = {kind});
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 2,
                        horizontal: 1,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        child: IntrinsicWidth(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  letterSpacing: -0.07,
                                  color: selected
                                      ? colors.primary
                                      : colors.onSurfaceMuted,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 2.5,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? colors.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(rFull),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _homeScreen(BuildContext context) {
    final colors = AppColors.of(context);
    final idea = _lastGood.isNotEmpty ? _lastGood.first : null;
    return BoardScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BoardTopBar(onSettings: _openSettings),
          if (idea != null)
            _IdeaStrip(option: idea, onTap: () => _applyIdea(idea)),
          const SizedBox(height: 26),
          Kicker(tr('trip_kicker')),
          const SizedBox(height: s12),
          _sentence(context),
          const Spacer(),
          const SizedBox(height: s24),
          Kicker(tr('how_you_travel')),
          const SizedBox(height: s8),
          Text(
            tr('sleep_in'),
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.12,
              color: colors.onSurfaceFaint,
            ),
          ),
          const SizedBox(height: s2),
          _prefRow(context),
          const SizedBox(height: s8),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('people'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.12,
                    color: colors.onSurfaceFaint,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: '${tr('people')}: ${peopleText(_adults)}',
                child: InkWell(
                  key: const Key('people-slot'),
                  borderRadius: BorderRadius.circular(rS),
                  onTap: _openPeopleSlot,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            peopleText(_adults),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                              fontFeatures: tabular,
                            ),
                          ),
                          const SizedBox(width: s4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: colors.onSurfaceFaint,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: s12),
          RichSwitchRow(
            title: tr('rich'),
            hint: tr('rich_hint'),
            value: _rich,
            switchKey: const Key('rich-switch'),
            onChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _rich = value);
            },
          ),
          const SizedBox(height: 40),
          BoardButton(
            key: const Key('find-button'),
            icon: Icons.flight_takeoff_rounded,
            label: tr('find'),
            onPressed: _run,
          ),
          const SizedBox(height: s12),
          Text(
            tr('find_note'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              height: 1.45,
              color: colors.onSurfaceFaint,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- searching

  bool get _roomsStarted =>
      _progressCity.isNotEmpty ||
      _stage.startsWith('rooms ') ||
      _stage.startsWith('Booking & Airbnb');

  Widget _searchingScreen(BuildContext context) {
    final colors = AppColors.of(context);
    final step0State = _originCodes.isNotEmpty ? 'done' : 'doing';
    final step1State = _originCodes.isEmpty
        ? 'todo'
        : (_roomsStarted ? 'done' : 'doing');
    final step2State = _roomsStarted ? 'doing' : 'todo';
    final step1Title = tr('step_flights', [
      '${_destCount > 0 ? _destCount : '…'}',
    ]);
    return BoardScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BoardTopBar(
            trailing: Semantics(
              button: true,
              label: tr('cancel'),
              child: InkWell(
                key: const Key('cancel-search'),
                onTap: _cancelSearch,
                borderRadius: BorderRadius.circular(rS),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    child: Center(
                      child: Text(
                        tr('cancel'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SummaryRow(title: _summaryTitle(), sub: _summarySub()),
          Container(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 34),
          _ThinkingDots(),
          const SizedBox(height: 22),
          Text(
            tr('searching_title'),
            style: TextStyle(
              fontFamily: 'Fraunces',
              fontSize: 27,
              fontWeight: FontWeight.w600,
              height: 1.15,
              letterSpacing: -0.27,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 26),
          Semantics(
            liveRegion: true,
            child: Column(
              children: [
                LoadingStep(
                  state: step0State,
                  title: tr('step_airports', [_home.text.trim()]),
                  sub: _originCodes.isNotEmpty ? _originCodes.join(', ') : null,
                ),
                const SizedBox(height: 13),
                LoadingStep(
                  state: step1State,
                  title: step1Title,
                  sub: step1State == 'todo' ? null : tr('step_flights_sub'),
                ),
                const SizedBox(height: 13),
                LoadingStep(
                  state: step2State,
                  title: tr('step_rooms'),
                  sub: _progressCity.isNotEmpty
                      ? _progressCity
                      : (_roomsStarted ? tr('step_rooms_sub') : null),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const ExcludeSemantics(child: SkeletonRow()),
          const ExcludeSemantics(child: SkeletonRow()),
          const ExcludeSemantics(child: SkeletonRow()),
          const SizedBox(height: 22),
          Text(
            tr('searching_note'),
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              height: 1.45,
              color: colors.onSurfaceFaint,
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- results

  List<TripOption> _shown() {
    final best = <String, TripOption>{};
    for (final option in _options) {
      final current = best[option.destination.city];
      if (current == null || option.total < current.total) {
        best[option.destination.city] = option;
      }
    }
    final list = best.values.toList()
      ..sort((a, b) => a.total.compareTo(b.total));
    return list;
  }

  Future<void> _refreshBoard() async {
    if (_airports == null) {
      _snack(tr('loading_airports'));
      return;
    }
    await _run();
  }

  Widget _boardNote(List<TripOption> options) {
    final colors = AppColors.of(context);
    final at = clock(_boardAt ?? DateTime.now());
    final origins = <String>[];
    for (final option in options) {
      if (!origins.contains(option.originAirport))
        origins.add(option.originAirport);
    }
    final extras = origins.length > 1 ? origins.sublist(1) : const <String>[];
    final orWord = lang == 'it' ? ' o ' : ' or ';
    final text =
        '${tr('price_note', [at])}'
        '${extras.isNotEmpty ? ' ${tr('price_note_other_airports', [extras.join(orWord)])}' : ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          height: 1.45,
          color: colors.onSurfaceFaint,
        ),
      ),
    );
  }

  Widget _boardList(BuildContext context, List<TripOption> options) {
    final colors = AppColors.of(context);
    final maxTotal = options.isEmpty ? 1.0 : options.last.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (options.length > 1)
          ListHead(
            left: tr('price_order'),
            right: tr('cities_updated', [
              options.length,
              clock(_boardAt ?? DateTime.now()),
            ]),
          ),
        for (var i = 1; i < options.length; i++)
          RankRow(
            key: Key('rank-row-${i + 1}'),
            rank: i + 1,
            option: options[i],
            ratio: maxTotal > 0 ? options[i].total / maxTotal : 1,
            onTap: () {
              HapticFeedback.selectionClick();
              _showDetails(options[i]);
            },
          ),
        if (options.length == 1)
          Padding(
            padding: const EdgeInsets.only(top: s12),
            child: Text(
              tr('only_one_city_note'),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                height: 1.45,
                color: colors.onSurfaceMuted,
              ),
            ),
          ),
        _boardNote(options),
      ],
    );
  }

  Widget _resultsScreen(BuildContext context) {
    final options = _shown();
    if (options.isEmpty) return _emptyOrErrorScreen(context);
    final hero = BoardHero(
      key: const Key('hero'),
      option: options.first,
      onTap: () => _showDetails(options.first),
    );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoardTopBar(onSettings: _openSettings),
        SummaryRow(
          title: _summaryTitle(),
          sub: _summarySub(),
          onChange: _goHome,
        ),
      ],
    );
    // La larghezza vera e' quella del riquadro in cui disegniamo, non quella
    // che la MediaQuery promette (nei widget test resta quella della finestra
    // di prova e il tabellone finiva largo in un riquadro da 360 px).
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 640;
      return BoardScaffold(
      onRefresh: _refreshBoard,
      child: wide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: s12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Flexible: la lastra si stringe invece di sbordare quando
                    // lo spazio e' meno di quanto la MediaQuery prometta
                    // (succede nei widget test, dove il riquadro e' stretto).
                    Flexible(child: SizedBox(width: 360, child: hero)),
                    const SizedBox(width: s24),
                    Expanded(child: _boardList(context, options)),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [header, hero, _boardList(context, options)],
            ),
    );
    });
  }

  // -------------------------------------------------------- empty / error

  bool get _isEuropeText {
    final value = _where.text.trim().toLowerCase();
    return value == 'in europa' ||
        value == 'in europe' ||
        value == 'anywhere in europe' ||
        value == 'europa' ||
        value == 'europe' ||
        value == tr('where_default').toLowerCase();
  }

  Future<void> _searchEurope() async {
    setState(() {
      _where.text = tr('where_default');
      _dropBudget = false;
      _skipIntentWindow = true;
    });
    await _run();
  }

  Widget _emptyOrErrorScreen(BuildContext context) {
    if (_phase == _Phase.error) return _errorScreen(context);
    return _emptyScreen(context);
  }

  Widget _emptyScreen(BuildContext context) {
    final budget = _lastBudget;
    final intent = _lastIntent;
    final (fromLong, toLong) = _longFromTo();
    final area = _where.text.trim();
    final body = budget != null
        ? tr('empty_body', [
            area,
            tr('under_budget', [budget.round()]),
            fromLong,
            toLong,
          ])
        : tr('empty_body_plain', [area, fromLong, toLong]);
    final specs =
        <
          ({Key key, String title, String sub, Future<void> Function() onTap})
        >[];
    if (budget != null) {
      specs.add((
        key: const Key('fix-drop-limit'),
        title: tr('fix_drop_limit', [budget.round()]),
        sub: tr('fix_drop_limit_sub'),
        onTap: () async {
          setState(() => _dropBudget = true);
          await _run();
        },
      ));
    }
    final shiftedFrom = _from.add(const Duration(days: 7));
    final shiftedTo = _to.add(const Duration(days: 7));
    final nightsArg = _nights.start.round() == _nights.end.round()
        ? '${_nights.start.round()}'
        : '${_nights.start.round()}–${_nights.end.round()}';
    specs.add((
      key: const Key('fix-shift'),
      title: tr('fix_shift_week'),
      sub: tr('fix_shift_week_sub', [
        dayMonth(shiftedFrom),
        dayMonth(shiftedTo),
        nightsArg,
      ]),
      onTap: () async {
        setState(() {
          _from = shiftedFrom;
          _to = shiftedTo;
          _skipIntentWindow = true;
        });
        await _run();
      },
    ));
    final zone =
        intent != null &&
        (intent.countries.isNotEmpty || intent.tags.isNotEmpty);
    if (zone && !_isEuropeText) {
      final last = _lastGood;
      final sub = last.isNotEmpty
          ? tr('fix_broaden_sub', [
              last.map((o) => o.destination.city).toSet().length,
              last.map((o) => o.total).reduce((a, b) => a < b ? a : b).round(),
            ])
          : tr('fix_broaden_sub_plain');
      specs.add((
        key: const Key('fix-broaden'),
        title: tr('fix_broaden'),
        sub: sub,
        onTap: _searchEurope,
      ));
    }
    final suggestions = [
      for (var i = 0; i < specs.length; i++)
        SuggestRow(
          key: specs[i].key,
          title: specs[i].title,
          sub: specs[i].sub,
          showBottomBorder: i == specs.length - 1,
          onTap: () => unawaited(specs[i].onTap()),
        ),
    ];
    return BoardScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BoardTopBar(onSettings: _openSettings),
          SummaryRow(
            title: _summaryTitle(),
            sub: _summarySub(withBudget: true),
            onChange: _goHome,
          ),
          const SizedBox(height: 30),
          StateBlock(
            icon: Icons.flight_takeoff_rounded,
            title: tr('empty_title'),
            body: body,
            footer: suggestions.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 26),
                    child: Column(children: suggestions),
                  ),
          ),
          const Spacer(),
          const SizedBox(height: s24),
          BoardButton(
            key: const Key('empty-cta'),
            label: tr('empty_cta'),
            onPressed: _searchEurope,
          ),
          const SizedBox(height: s8),
          QuietButton(
            key: const Key('change-search'),
            label: tr('change_search'),
            onPressed: _goHome,
          ),
        ],
      ),
    );
  }

  Widget _errorScreen(BuildContext context) {
    final colors = AppColors.of(context);
    final last = _lastGood;
    return BoardScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BoardTopBar(onSettings: _openSettings),
          SummaryRow(
            title: _summaryTitle(),
            sub: _summarySub(),
            onChange: _goHome,
          ),
          const SizedBox(height: 30),
          StateBlock(
            icon: Icons.error_outline_rounded,
            error: true,
            title: _errorTitle ?? tr('error_title'),
            body: _errorBody ?? tr('error_body'),
          ),
          const SizedBox(height: 22),
          BoardButton(
            key: const Key('retry'),
            label: tr('retry'),
            onPressed: _run,
          ),
          const SizedBox(height: s8),
          QuietButton(
            key: const Key('change-search'),
            label: tr('change_search'),
            onPressed: _goHome,
          ),
          if (last.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              tr('last_board', [clock(_boardAt ?? DateTime.now())]),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.12,
                color: colors.onSurfaceFaint,
              ),
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < last.length && i < 2; i++)
              RankRow(
                key: Key('ghost-$i'),
                rank: i + 1,
                option: last[i],
                ratio: 1,
                ghost: true,
                onTap: () => _showDetails(last[i]),
              ),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final Widget screen = switch (_phase) {
      _Phase.home => _homeScreen(context),
      _Phase.searching => _searchingScreen(context),
      _Phase.results => _resultsScreen(context),
      _Phase.empty => _emptyScreen(context),
      _Phase.error => _errorScreen(context),
    };
    return PopScope(
      canPop: _phase != _Phase.searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == _Phase.searching) _cancelSearch();
      },
      child: Stack(
        children: [
          screen,
          if (_web != null)
            Positioned(
              left: -1300,
              top: 0,
              width: 1280,
              height: 1800,
              child: IgnorePointer(child: WebViewWidget(controller: _web!)),
            ),
        ],
      ),
    );
  }
}

class _IdeaStrip extends StatelessWidget {
  const _IdeaStrip({required this.option, required this.onTap});

  final TripOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final city = option.destination.city;
    final total = option.total.round();
    return Semantics(
      button: true,
      label: tr('idea_semantics', [city, total]),
      child: ExcludeSemantics(
        child: InkWell(
          key: const Key('idea-strip'),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colors.outlineVariant),
                bottom: BorderSide(color: colors.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                const TrailDots(count: 4, animate: false),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('idea_today'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.12,
                          color: colors.onSurfaceMuted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        tr('idea_value', [city, total]),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.onSurfaceMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({
    required this.langChoice,
    required this.themeChoice,
    required this.ai,
    required this.aiEnabled,
    required this.onLanguage,
    required this.onTheme,
    required this.onSaveAi,
    required this.onAiEnabled,
    required this.onAdvanced,
  });

  final String langChoice;
  final String themeChoice;
  final AiConfig ai;
  final bool aiEnabled;
  final void Function(String) onLanguage;
  final void Function(String) onTheme;
  final Future<void> Function(AiConfig) onSaveAi;
  final Future<void> Function(bool) onAiEnabled;
  final VoidCallback onAdvanced;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late String _lang = widget.langChoice;
  late String _theme = widget.themeChoice;
  late final TextEditingController _key = TextEditingController(
    text: widget.ai.key,
  );
  bool _obscure = true;
  late bool _aiOn = widget.aiEnabled;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final keyText = _key.text.trim();
    if (keyText.isEmpty) return;
    final model = widget.ai.model.isEmpty
        ? AiConfig.defaultModel
        : widget.ai.model;
    final base = widget.ai.baseUrl.isEmpty
        ? AiConfig.defaultBaseUrl
        : widget.ai.baseUrl;
    await widget.onSaveAi(AiConfig(key: keyText, model: model, baseUrl: base));
    await widget.onAiEnabled(true);
    if (!mounted) return;
    setState(() => _aiOn = true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('ai_saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final media = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.94),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceOverlay,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(rXl)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              screenMargin,
              s8,
              screenMargin,
              s24 + media.viewPadding.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outline,
                      borderRadius: BorderRadius.circular(rFull),
                    ),
                  ),
                ),
                const SizedBox(height: s4),
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Transform.translate(
                        offset: const Offset(-12, 0),
                        child: BoardIconButton(
                          key: const Key('settings-close'),
                          icon: Icons.arrow_back_rounded,
                          label: tr('close'),
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          tr('settings'),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.07,
                            color: colors.onSurfaceMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: s16),
                FieldLabel(tr('language')),
                SegmentedSetting(
                  segments: [
                    (
                      value: 'system',
                      label: tr('lang_system'),
                      key: const Key('lang-system'),
                    ),
                    (
                      value: 'it',
                      label: tr('lang_it'),
                      key: const Key('lang-it'),
                    ),
                    (
                      value: 'en',
                      label: tr('lang_en'),
                      key: const Key('lang-en'),
                    ),
                  ],
                  selected: _lang,
                  onChanged: (value) {
                    setState(() => _lang = value);
                    widget.onLanguage(value);
                  },
                ),
                const SizedBox(height: s12),
                Text(
                  tr('language_help'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.5,
                    color: colors.onSurfaceMuted,
                  ),
                ),
                const SizedBox(height: s24),
                Divider(color: colors.outlineVariant, height: 1),
                const SizedBox(height: s20),
                FieldLabel(tr('theme')),
                SegmentedSetting(
                  segments: [
                    (
                      value: 'system',
                      label: tr('theme_system'),
                      key: const Key('theme-system'),
                    ),
                    (
                      value: 'light',
                      label: tr('theme_light'),
                      key: const Key('theme-light'),
                    ),
                    (
                      value: 'dark',
                      label: tr('theme_dark'),
                      key: const Key('theme-dark'),
                    ),
                  ],
                  selected: _theme,
                  onChanged: (value) {
                    setState(() => _theme = value);
                    widget.onTheme(value);
                  },
                ),
                const SizedBox(height: s12),
                Text(
                  tr('theme_help'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.5,
                    color: colors.onSurfaceMuted,
                  ),
                ),
                const SizedBox(height: s24),
                Divider(color: colors.outlineVariant, height: 1),
                const SizedBox(height: s20),
                FieldLabel(tr('ai_section')),
                const SizedBox(height: s8),
                RichSwitchRow(
                  title: tr('ai_switch'),
                  hint: tr('ai_switch_hint'),
                  value: _aiOn,
                  switchKey: const Key('ai-switch'),
                  onChanged: (value) {
                    setState(() => _aiOn = value);
                    widget.onAiEnabled(value);
                  },
                ),
                const SizedBox(height: s16),
                FieldLabel(tr('api_key')),
                TextField(
                  key: const Key('ai-key-field'),
                  controller: _key,
                  obscureText: _obscure,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    letterSpacing: 0.6,
                    fontFeatures: tabular,
                    color: colors.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: 'sk-…',
                    suffixIcon: IconButton(
                      key: const Key('ai-key-toggle'),
                      tooltip: _obscure ? tr('show_key') : tr('hide_key'),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                        color: colors.onSurfaceMuted,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: s8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_key.text.trim().isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        tr('api_key_hint'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          height: 1.4,
                          color: colors.onSurfaceFaint,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: s4),
                QuietButton(
                  key: const Key('ai-save'),
                  label: tr('save'),
                  alignStart: true,
                  onPressed: _save,
                ),
                QuietButton(
                  key: const Key('open-ai'),
                  label: tr('ai_advanced'),
                  alignStart: true,
                  onPressed: widget.onAdvanced,
                ),
                const SizedBox(height: s32),
                Text(
                  tr('version_note'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    height: 1.45,
                    color: colors.onSurfaceFaint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La WebView travestita da WebScraper: apre la pagina, aspetta che il
/// Javascript del sito abbia disegnato le schede, poi le legge.
class WebViewScraper implements WebScraper {
  WebViewScraper(this.controller) {
    controller.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) {
          final load = _load;
          if (load != null && !load.isCompleted) load.complete();
        },
      ),
    );
  }

  final WebViewController controller;
  Completer<void>? _load;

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
      await Future<void>.delayed(
        Duration(milliseconds: attempt == 0 ? 1200 : 1000),
      );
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

/// I puntini che saltellano mentre l'app cerca.
class _ThinkingDots extends StatelessWidget {
  const _ThinkingDots();

  @override
  Widget build(BuildContext context) {
    return const TrailDots(count: 6, animate: true);
  }
}
