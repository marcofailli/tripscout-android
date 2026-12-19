import 'dart:convert';
import 'dart:io';

/// Cache su disco: sopravvive alla chiusura dell'app e rende la seconda
/// ricerca quasi gratuita (le tariffe cambiano, ma non ogni minuto).
class DiskCache {
  DiskCache(this.file);

  final File file;
  final Map<String, (DateTime, dynamic)> _entries = {};
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return;
      raw.forEach((key, value) {
        if (value is! Map) return;
        final saved = DateTime.tryParse('${value['at']}');
        if (saved == null) return;
        _entries['$key'] = (saved, value['data']);
      });
    } catch (_) {
      // un file corrotto non deve impedire la ricerca
      _entries.clear();
    }
  }

  Future<T?> get<T>(String key, Duration ttl) async {
    await _ensureLoaded();
    final entry = _entries[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.$1) > ttl) {
      _entries.remove(key);
      return null;
    }
    return entry.$2 as T?;
  }

  Future<void> put(String key, dynamic value) async {
    await _ensureLoaded();
    _entries[key] = (DateTime.now(), value);
    await _flush();
  }

  Future<void> _flush() async {
    try {
      await file.parent.create(recursive: true);
      final payload = {
        for (final entry in _entries.entries)
          entry.key: {
            'at': entry.value.$1.toIso8601String(),
            'data': entry.value.$2,
          },
      };
      await file.writeAsString(jsonEncode(payload));
    } catch (_) {
      // la cache e' un lusso, non un requisito
    }
  }

  int get length => _entries.length;
}
