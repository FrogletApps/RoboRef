import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/sku_utils.dart';
import '../../features/event_selection/screens/event_selection_screen.dart';
import '../../features/event_workspace/screens/event_workspace_screen.dart';
import '../../features/home/screens/changelog_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/home/screens/share_screen.dart';
import '../../features/rules/screens/rules_screen.dart';
import '../../features/settings/screens/privacy_policy_screen.dart';
import '../../features/settings/screens/settings_screen.dart';

/// Canonical web and in-app path routes for RoboRef.
abstract final class AppRoutes {
  static const String home = '/';
  static const String events = '/events';
  static const String share = '/share';
  static const String settings = '/settings';
  static const String changelog = '/changelog';
  static const String privacy = '/privacy';
  static const String rules = '/rules';
  static const String eventPrefix = '/event';

  static const List<String> eventTabs = [
    'matches',
    'teams',
    'notes',
    'rules',
    'settings',
  ];

  static String tabNameForIndex(int index) {
    if (index < 0 || index >= eventTabs.length) {
      return eventTabs.first;
    }
    return eventTabs[index];
  }

  static int tabIndexForName(String? name) {
    if (name == null || name.isEmpty) return 0;
    final normalized = name.trim().toLowerCase();
    if (normalized == 'manage') return 4;
    final idx = eventTabs.indexOf(normalized);
    return idx >= 0 ? idx : 0;
  }

  /// Builds a canonical path for an event workspace, e.g. `/event/RE-V5RC-26-0042`
  /// or `/event/RE-V5RC-26-0042/teams`.
  static String eventPath(String sku, {int? tabIndex}) {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return home;
    final encodedSku = Uri.encodeComponent(cleanSku);
    if (tabIndex == null || tabIndex <= 0 || tabIndex >= eventTabs.length) {
      return '$eventPrefix/$encodedSku';
    }
    return '$eventPrefix/$encodedSku/${eventTabs[tabIndex]}';
  }
}

enum AppRouteKind {
  home,
  events,
  share,
  settings,
  changelog,
  privacy,
  rules,
  eventWorkspace,
}

class ParsedAppRoute {
  final AppRouteKind kind;
  final String canonicalPath;
  final String? sku;
  final int tabIndex;
  final String? joinShare;

  static const ParsedAppRoute home = ParsedAppRoute(
    kind: AppRouteKind.home,
    canonicalPath: AppRoutes.home,
  );

  const ParsedAppRoute({
    required this.kind,
    required this.canonicalPath,
    this.sku,
    this.tabIndex = 0,
    this.joinShare,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ParsedAppRoute &&
        other.kind == kind &&
        other.canonicalPath == canonicalPath &&
        other.sku == sku &&
        other.tabIndex == tabIndex &&
        other.joinShare == joinShare;
  }

  @override
  int get hashCode => Object.hash(kind, canonicalPath, sku, tabIndex, joinShare);
}

/// Parses browser/platform route information into [ParsedAppRoute] and restores
/// canonical path URLs for Navigator 2.0 history tracking.
class AppRouteInformationParser extends RouteInformationParser<ParsedAppRoute> {
  const AppRouteInformationParser();

  @override
  Future<ParsedAppRoute> parseRouteInformation(RouteInformation routeInformation) {
    return SynchronousFuture<ParsedAppRoute>(
      AppRouter.parseRoute(routeInformation.uri.toString()),
    );
  }

  @override
  RouteInformation? restoreRouteInformation(ParsedAppRoute configuration) {
    return RouteInformation(uri: Uri.parse(configuration.canonicalPath));
  }
}

class _AppPageRun {
  final LocalKey key;
  final ParsedAppRoute route;
  final int startIndex;
  final int endIndex;

  const _AppPageRun({
    required this.key,
    required this.route,
    required this.startIndex,
    required this.endIndex,
  });
}

/// Navigator 2.0 router delegate supporting Web Back/Forward history and mobile
/// native back gestures across both top-level pages and Event Workspace tabs.
class AppRouterDelegate extends RouterDelegate<ParsedAppRoute>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<ParsedAppRoute> {
  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  final List<ParsedAppRoute> _stack = [ParsedAppRoute.home];
  List<_AppPageRun> _activeRuns = const [];
  static const int _maxHistoryLength = 50;

  @visibleForTesting
  List<ParsedAppRoute> get history => List.unmodifiable(_stack);

  @override
  ParsedAppRoute get currentConfiguration =>
      _stack.isNotEmpty ? _stack.last : ParsedAppRoute.home;

  void _trimHistory() {
    while (_stack.length > _maxHistoryLength) {
      _stack.removeAt(1);
    }
  }

  void _dismissImperativeOverlays() {
    final nav = navigatorKey.currentState;
    if (nav != null) {
      nav.popUntil((route) => route.settings is Page);
    }
  }

  @override
  Future<void> setInitialRoutePath(ParsedAppRoute configuration) {
    _stack.clear();
    _stack.add(ParsedAppRoute.home);
    if (configuration.kind != AppRouteKind.home) {
      _stack.add(configuration);
    }
    return SynchronousFuture<void>(null);
  }

  @override
  Future<void> setNewRoutePath(ParsedAppRoute configuration) {
    _dismissImperativeOverlays();
    if (_stack.isNotEmpty &&
        _stack.last.canonicalPath == configuration.canonicalPath &&
        _stack.last.joinShare == configuration.joinShare) {
      return SynchronousFuture<void>(null);
    }
    if (configuration.kind == AppRouteKind.home) {
      _stack
        ..clear()
        ..add(ParsedAppRoute.home);
    } else if (_stack.isNotEmpty &&
        _stack.last.canonicalPath == configuration.canonicalPath) {
      _stack[_stack.length - 1] = configuration;
    } else {
      int matchIdx = -1;
      for (int i = _stack.length - 2; i >= 0; i--) {
        if (_stack[i].canonicalPath == configuration.canonicalPath) {
          matchIdx = i;
          break;
        }
      }
      if (matchIdx >= 0) {
        _stack.removeRange(matchIdx + 1, _stack.length);
        if (configuration.joinShare != null &&
            configuration.joinShare != _stack[matchIdx].joinShare) {
          _stack[matchIdx] = configuration;
        }
      } else {
        if (_stack.isEmpty) {
          _stack.add(ParsedAppRoute.home);
        }
        _stack.add(configuration);
        _trimHistory();
      }
    }
    notifyListeners();
    return SynchronousFuture<void>(null);
  }

  void push(String path) {
    final parsed = AppRouter.parseRoute(path);
    if (_stack.isNotEmpty &&
        _stack.last.canonicalPath == parsed.canonicalPath &&
        _stack.last.joinShare == parsed.joinShare) {
      return;
    }
    if (parsed.kind == AppRouteKind.home) {
      goHome();
      return;
    }
    _stack.add(parsed);
    _trimHistory();
    notifyListeners();
  }

  void pushReplacement(String path) {
    final parsed = AppRouter.parseRoute(path);
    if (parsed.kind == AppRouteKind.home) {
      goHome();
      return;
    }
    if (_stack.length > 1) {
      _stack[_stack.length - 1] = parsed;
    } else {
      _stack.add(parsed);
    }
    notifyListeners();
  }

  void goHome() {
    _dismissImperativeOverlays();
    if (_stack.length == 1 && _stack.first.kind == AppRouteKind.home) {
      return;
    }
    _stack
      ..clear()
      ..add(ParsedAppRoute.home);
    notifyListeners();
  }

  @override
  Future<bool> popRoute() async {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return false;

    bool topIsImperative = false;
    navigator.popUntil((route) {
      topIsImperative = route.settings is! Page;
      return true;
    });
    if (topIsImperative) {
      return navigator.maybePop();
    }

    if (_stack.length > 1) {
      final top = _stack.last;
      final prev = _stack[_stack.length - 2];
      if (top.kind == AppRouteKind.eventWorkspace &&
          prev.kind == AppRouteKind.eventWorkspace &&
          top.sku == prev.sku) {
        _stack.removeLast();
        notifyListeners();
        return true;
      }
      return navigator.maybePop();
    }
    return false;
  }

  List<_AppPageRun> _computePageRuns() {
    if (_stack.isEmpty) {
      return const [
        _AppPageRun(
          key: ValueKey('${AppRoutes.home}_0'),
          route: ParsedAppRoute.home,
          startIndex: 0,
          endIndex: 0,
        ),
      ];
    }

    final runs = <_AppPageRun>[];
    for (int i = 0; i < _stack.length; i++) {
      final entry = _stack[i];
      if (entry.kind == AppRouteKind.eventWorkspace) {
        int end = i;
        while (end + 1 < _stack.length &&
            _stack[end + 1].kind == AppRouteKind.eventWorkspace &&
            _stack[end + 1].sku == entry.sku) {
          end++;
        }
        runs.add(
          _AppPageRun(
            key: ValueKey('event_${entry.sku}_$i'),
            route: _stack[end],
            startIndex: i,
            endIndex: end,
          ),
        );
        i = end;
      } else {
        runs.add(
          _AppPageRun(
            key: ValueKey('${entry.canonicalPath}_$i'),
            route: entry,
            startIndex: i,
            endIndex: i,
          ),
        );
      }
    }
    return runs;
  }

  @override
  Widget build(BuildContext context) {
    _activeRuns = _computePageRuns();
    return Navigator(
      key: navigatorKey,
      pages: _activeRuns
          .map(
            (run) => MaterialPage<void>(
              key: run.key,
              name: run.route.canonicalPath,
              child: AppRouter._buildScreen(run.route),
            ),
          )
          .toList(growable: false),
      onDidRemovePage: (page) {
        final runIdx = _activeRuns.indexWhere((r) => r.key == page.key);
        if (runIdx < 0) return;
        final run = _activeRuns[runIdx];
        if (run.endIndex < _stack.length &&
            _stack[run.startIndex].kind == run.route.kind &&
            _stack[run.startIndex].sku == run.route.sku &&
            (run.route.kind == AppRouteKind.eventWorkspace ||
                _stack[run.startIndex].canonicalPath == run.route.canonicalPath)) {
          _stack.removeRange(run.startIndex, run.endIndex + 1);
          if (_stack.isEmpty) {
            _stack.add(ParsedAppRoute.home);
          }
          notifyListeners();
        }
      },
    );
  }
}

/// Centralized path-based router for RoboRef across Web, Android, iOS, and Desktop.
abstract final class AppRouter {
  /// Whether the app should behave as native iOS (either running on native iOS
  /// or when Debug Mode "Emulate iOS" is enabled in local/test deployments).
  static bool isEffectiveIosPlatform({
    bool isWeb = kIsWeb,
    TargetPlatform? targetPlatform,
    bool emulateIos = false,
    AppEnvironment? environment,
  }) {
    final env = environment ?? getAppEnvironment();
    if (emulateIos && (env == AppEnvironment.local || env == AppEnvironment.test)) {
      return true;
    }
    final platform = targetPlatform ?? defaultTargetPlatform;
    return !isWeb && platform == TargetPlatform.iOS;
  }

  /// Whether the in-app Change Log is available on the current platform.
  /// Hidden on native iOS builds (Apple App Store Guideline 2.3.10), while
  /// remaining available on Android, Desktop, and Web/PWA (including iOS Safari).
  static bool isChangelogAvailable({
    bool isWeb = kIsWeb,
    TargetPlatform? targetPlatform,
    bool emulateIos = false,
    AppEnvironment? environment,
  }) {
    return !isEffectiveIosPlatform(
      isWeb: isWeb,
      targetPlatform: targetPlatform,
      emulateIos: emulateIos,
      environment: environment,
    );
  }

  /// Parses a raw route string (e.g. `/changelog`, `/event/RE-V5RC-26-0042/teams`)
  /// into a normalized [ParsedAppRoute]. Unknown paths fall back to [AppRoutes.home].
  static ParsedAppRoute parseRoute(
    String? rawRouteName, {
    bool isWeb = kIsWeb,
    TargetPlatform? targetPlatform,
  }) {
    final raw = (rawRouteName == null || rawRouteName.trim().isEmpty)
        ? AppRoutes.home
        : rawRouteName.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null) {
      return const ParsedAppRoute(
        kind: AppRouteKind.home,
        canonicalPath: AppRoutes.home,
      );
    }

    final segments = uri.pathSegments
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (segments.isEmpty) {
      final skuParam = _queryParamCaseInsensitive(uri.queryParameters, const ['sku']);
      final cleanSku =
          (skuParam != null && skuParam.trim().isNotEmpty) ? skuParam.trim().toUpperCase() : null;
      if (cleanSku != null) {
        final joinShare = _queryParamCaseInsensitive(
          uri.queryParameters,
          const ['joinshare', 'join', 'shareid'],
        );
        final cleanJoinShare =
            (joinShare != null && joinShare.trim().isNotEmpty)
                ? joinShare.trim().toUpperCase()
                : null;
        return ParsedAppRoute(
          kind: AppRouteKind.eventWorkspace,
          canonicalPath: AppRoutes.eventPath(cleanSku),
          sku: cleanSku,
          tabIndex: 0,
          joinShare: cleanJoinShare,
        );
      }
      return const ParsedAppRoute(
        kind: AppRouteKind.home,
        canonicalPath: AppRoutes.home,
      );
    }

    final first = segments.first.toLowerCase();
    switch (first) {
      case 'events':
        return const ParsedAppRoute(
          kind: AppRouteKind.events,
          canonicalPath: AppRoutes.events,
        );
      case 'share':
        return const ParsedAppRoute(
          kind: AppRouteKind.share,
          canonicalPath: AppRoutes.share,
        );
      case 'settings':
        return const ParsedAppRoute(
          kind: AppRouteKind.settings,
          canonicalPath: AppRoutes.settings,
        );
      case 'changelog':
        if (!isChangelogAvailable(isWeb: isWeb, targetPlatform: targetPlatform)) {
          return const ParsedAppRoute(
            kind: AppRouteKind.home,
            canonicalPath: AppRoutes.home,
          );
        }
        return const ParsedAppRoute(
          kind: AppRouteKind.changelog,
          canonicalPath: AppRoutes.changelog,
        );
      case 'privacy':
        return const ParsedAppRoute(
          kind: AppRouteKind.privacy,
          canonicalPath: AppRoutes.privacy,
        );
      case 'rules':
        return const ParsedAppRoute(
          kind: AppRouteKind.rules,
          canonicalPath: AppRoutes.rules,
        );
      case 'event':
        if (segments.length >= 2) {
          final sku = Uri.decodeComponent(segments[1]).trim().toUpperCase();
          if (sku.isNotEmpty) {
            final tabIndex = segments.length >= 3
                ? AppRoutes.tabIndexForName(segments[2])
                : 0;
            final joinShare = _queryParamCaseInsensitive(
              uri.queryParameters,
              const ['joinshare', 'join', 'shareid'],
            );
            final cleanJoinShare =
                (joinShare != null && joinShare.trim().isNotEmpty)
                    ? joinShare.trim().toUpperCase()
                    : null;
            return ParsedAppRoute(
              kind: AppRouteKind.eventWorkspace,
              canonicalPath: AppRoutes.eventPath(sku, tabIndex: tabIndex),
              sku: sku,
              tabIndex: tabIndex,
              joinShare: cleanJoinShare,
            );
          }
        }
        return const ParsedAppRoute(
          kind: AppRouteKind.home,
          canonicalPath: AppRoutes.home,
        );
      default:
        return const ParsedAppRoute(
          kind: AppRouteKind.home,
          canonicalPath: AppRoutes.home,
        );
    }
  }

  static String? _queryParamCaseInsensitive(
    Map<String, String> params,
    List<String> lowerKeys,
  ) {
    for (final key in lowerKeys) {
      for (final entry in params.entries) {
        if (entry.key.toLowerCase() == key && entry.value.trim().isNotEmpty) {
          return entry.value;
        }
      }
    }
    return null;
  }

  static Widget _buildScreen(ParsedAppRoute parsed) {
    switch (parsed.kind) {
      case AppRouteKind.home:
        return const HomeScreen();
      case AppRouteKind.events:
        return const EventSelectionScreen();
      case AppRouteKind.share:
        return const ShareScreen();
      case AppRouteKind.settings:
        return const SettingsScreen();
      case AppRouteKind.changelog:
        if (!isChangelogAvailable()) {
          return const HomeScreen();
        }
        return const ChangeLogScreen();
      case AppRouteKind.privacy:
        return const PrivacyPolicyScreen();
      case AppRouteKind.rules:
        return const RulesScreen();
      case AppRouteKind.eventWorkspace:
        return EventWorkspaceScreen(
          initialSku: parsed.sku,
          initialTabIndex: parsed.tabIndex,
          initialJoinShare: parsed.joinShare,
        );
    }
  }

  /// Builds a [MaterialPageRoute] for a path string, preserving [RouteSettings.name]
  /// so Flutter Web updates the browser address bar automatically.
  static Route<dynamic> routeForPath(String path) {
    final parsed = parseRoute(path);
    return MaterialPageRoute<void>(
      settings: RouteSettings(name: parsed.canonicalPath),
      builder: (_) => _buildScreen(parsed),
    );
  }

  /// Passed to [MaterialApp.onGenerateRoute].
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    return routeForPath(settings.name ?? AppRoutes.home);
  }

  /// Passed to [MaterialApp.onGenerateInitialRoutes].
  /// Deep links (e.g. `/changelog`, `/event/RE-V5RC-26-0042/teams`) are stacked on top
  /// of [AppRoutes.home] so the AppBar back button returns cleanly to Home.
  static List<Route<dynamic>> onGenerateInitialRoutes(String initialRouteName) {
    final parsed = parseRoute(initialRouteName);
    final homeRoute = routeForPath(AppRoutes.home);
    if (parsed.kind == AppRouteKind.home) {
      return [homeRoute];
    }
    return [homeRoute, routeForPath(initialRouteName)];
  }

  /// Returns the enclosing [AppRouterDelegate] when running inside `MaterialApp.router`,
  /// or `null` in isolated widget tests using a plain `MaterialApp`.
  static AppRouterDelegate? maybeDelegateOf(BuildContext context) {
    final router = Router.maybeOf(context);
    final delegate = router?.routerDelegate;
    return delegate is AppRouterDelegate ? delegate : null;
  }

  /// Creates the [RouterConfig] for `MaterialApp.router`, preserving initial query parameters
  /// (e.g. `?sku=...` or `?joinShare=...`).
  static RouterConfig<ParsedAppRoute> createConfig({
    String? initialPath,
    AppRouterDelegate? delegate,
  }) {
    final resolvedInitialPath =
        initialPath ?? WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    final trimmed = resolvedInitialPath.trim();
    final initialUri = trimmed.isEmpty
        ? Uri.parse(AppRoutes.home)
        : (Uri.tryParse(trimmed) ?? Uri.parse(AppRoutes.home));
    return RouterConfig<ParsedAppRoute>(
      routerDelegate: delegate ?? AppRouterDelegate(),
      routeInformationParser: const AppRouteInformationParser(),
      routeInformationProvider: PlatformRouteInformationProvider(
        initialRouteInformation: RouteInformation(uri: initialUri),
      ),
      backButtonDispatcher: RootBackButtonDispatcher(),
    );
  }

  /// Pushes a canonical path route onto the enclosing [AppRouterDelegate] (updating
  /// Web history and mobile back stack) or falls back to [Navigator.push] in isolated tests.
  static Future<T?> push<T>(BuildContext context, String path) {
    final delegate = maybeDelegateOf(context);
    if (delegate != null) {
      delegate.push(path);
      return Future<T?>.value(null);
    }
    final parsed = parseRoute(path);
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        settings: RouteSettings(name: parsed.canonicalPath),
        builder: (_) => _buildScreen(parsed),
      ),
    );
  }

  /// Replaces the current route with a canonical path route on the enclosing
  /// [AppRouterDelegate] or falls back to [Navigator.pushReplacement] in isolated tests.
  static Future<T?> pushReplacement<T, TO>(BuildContext context, String path) {
    final delegate = maybeDelegateOf(context);
    if (delegate != null) {
      Router.neglect(context, () => delegate.pushReplacement(path));
      return Future<T?>.value(null);
    }
    final parsed = parseRoute(path);
    return Navigator.of(context).pushReplacement<T, TO>(
      MaterialPageRoute<T>(
        settings: RouteSettings(name: parsed.canonicalPath),
        builder: (_) => _buildScreen(parsed),
      ),
    );
  }

  /// Returns to the Home screen (`/`), clearing intermediate routes and overlays.
  static void goHome(BuildContext context) {
    final delegate = maybeDelegateOf(context);
    if (delegate != null) {
      delegate.goHome();
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Replaces the current browser URL on Flutter Web (e.g. when switching tabs inside
  /// [EventWorkspaceScreen]) without pushing an extra browser history entry.
  static void updateBrowserUrl(String path) {
    if (!kIsWeb) return;
    final parsed = parseRoute(path);
    try {
      SystemNavigator.routeInformationUpdated(
        uri: Uri.parse(parsed.canonicalPath),
        replace: true,
      );
    } catch (_) {}
  }
}
