import 'logger.dart';
import 'config.dart';

class UserActionTrail {
  static final UserActionTrail _instance = UserActionTrail._internal();
  factory UserActionTrail() => _instance;
  UserActionTrail._internal();

  final _trail = <Map<String, dynamic>>[];

  /// Maximum items in trail - uses global config (default: 100)
  int get maxItems => autoLoggerConfig.userTrailMaxItems;

  List<Map<String, dynamic>> get trail => List.unmodifiable(_trail);

  void record(String action, {Map<String, dynamic>? details}) {
    final entry = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'action': action,
      if (details != null) ...details,
    };
    _trail.add(entry);
    if (_trail.length > maxItems) _trail.removeAt(0);
    
    logger.log(level: LogLevel.debug, component: LogComponent.ui, eventType: 'USER_ACTION',
        message: action, metadata: details);
  }

  void recordTap(String widget, {double? x, double? y}) =>
      record('TAP', details: {'widget': widget, if (x != null) 'x': x, if (y != null) 'y': y});

  void recordScroll(String widget, double offset) =>
      record('SCROLL', details: {'widget': widget, 'offset': offset});

  void recordInput(String field, {int? length}) =>
      record('INPUT', details: {'field': field, if (length != null) 'length': length});

  void recordButton(String button) =>
      record('BUTTON', details: {'button': button});

  void recordNavigation(String from, String to) =>
      record('NAVIGATE', details: {'from': from, 'to': to});

  List<Map<String, dynamic>> getRecentActions(int count) =>
      _trail.length <= count ? List.from(_trail) : _trail.sublist(_trail.length - count);

  String hashTrail(List<Map<String, dynamic>> trail) {
    final raw = trail.map((e) => '${e['action']}:${e['widget'] ?? e['route'] ?? ''}').join('|');
    var hash = 0;
    for (var i = 0; i < raw.length; i++) {
      hash = ((hash << 5) - hash) + raw.codeUnitAt(i);
      hash &= 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0').toUpperCase();
  }

  /// Get recent actions with their hash for deduplication
  ({List<Map<String, dynamic>> trail, String hash}) getRecentWithHash(int count) {
    final trail = getRecentActions(count);
    return (trail: trail, hash: hashTrail(trail));
  }

  void clear() => _trail.clear();
}

final userTrail = UserActionTrail();
