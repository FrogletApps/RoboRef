import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const String kExternalBrowserChannelName = 'app.roboref/external_browser';
const MethodChannel _externalBrowserChannel = MethodChannel(kExternalBrowserChannelName);

typedef LaunchUrlCallback = Future<bool> Function(Uri url, {LaunchMode mode});

@visibleForTesting
LaunchUrlCallback? debugLaunchUrlOverride;

const Set<String> _allowedExternalSchemes = {'http', 'https', 'mailto'};

/// Returns true when [host] is a RoboRef domain registered as an App Link.
bool isRoboRefAppLinkHost(String host) {
  final normalized = host.toLowerCase();
  return normalized == 'roboref.app' || normalized == 'test.roboref.app';
}

/// Launches [uri] in an external browser or mail client.
///
/// On Android, RoboRef registers unpathed `autoVerify` App Link filters for
/// `roboref.app` and `test.roboref.app` so QR deep links open in the app.
/// Calling `url_launcher` directly on those HTTP(S) URLs loops back into
/// RoboRef instead of opening the web browser, so this helper routes them
/// through the native `app.roboref/external_browser` channel.
Future<bool> launchExternalUrl(
  Uri uri, {
  bool? isWebOverride,
  TargetPlatform? targetPlatformOverride,
}) async {
  final scheme = uri.scheme.toLowerCase();
  if (!_allowedExternalSchemes.contains(scheme)) {
    return false;
  }

  final isWeb = isWebOverride ?? kIsWeb;
  final platform = targetPlatformOverride ?? defaultTargetPlatform;

  if (!isWeb &&
      platform == TargetPlatform.android &&
      (scheme == 'http' || scheme == 'https') &&
      isRoboRefAppLinkHost(uri.host)) {
    try {
      final launched = await _externalBrowserChannel.invokeMethod<bool>(
        'openInBrowser',
        {'url': uri.toString()},
      );
      return launched == true;
    } on MissingPluginException {
      final launcher = debugLaunchUrlOverride ?? launchUrl;
      return launcher(uri, mode: LaunchMode.externalApplication);
    }
  }

  final launcher = debugLaunchUrlOverride ?? launchUrl;
  return launcher(uri, mode: LaunchMode.externalApplication);
}
