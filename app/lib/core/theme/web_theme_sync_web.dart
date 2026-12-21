import 'dart:js_interop';
import 'package:web/web.dart' as web;

import 'web_theme_sync.dart';

void syncWebThemeImpl(WebThemeVisualConfig config) {
  final root = web.document.documentElement;
  if (root != null && root.isA<web.HTMLElement>()) {
    final htmlEl = root as web.HTMLElement;
    htmlEl.style.backgroundColor = config.backgroundHex;
    htmlEl.style.colorScheme = config.colorScheme;
    if (config.dataTheme != null) {
      htmlEl.setAttribute('data-theme', config.dataTheme!);
    } else {
      htmlEl.removeAttribute('data-theme');
    }
  }

  final body = web.document.body;
  if (body != null) {
    body.style.backgroundColor = config.backgroundHex;
  }

  final head = web.document.head;
  if (head == null) return;

  // Remove boot-time media-query theme-color tags so the single dynamic tag
  // reflects both OS changes and in-app theme overrides.
  web.document.querySelector('#roboref-theme-color-light')?.remove();
  web.document.querySelector('#roboref-theme-color-dark')?.remove();

  final existingThemeMeta = web.document.querySelector('#roboref-theme-color');
  final web.HTMLMetaElement themeMeta;
  if (existingThemeMeta != null && existingThemeMeta.isA<web.HTMLMetaElement>()) {
    themeMeta = existingThemeMeta as web.HTMLMetaElement;
  } else {
    themeMeta = web.HTMLMetaElement()
      ..id = 'roboref-theme-color'
      ..name = 'theme-color';
    head.insertBefore(themeMeta, head.firstChild);
  }
  themeMeta.removeAttribute('media');
  themeMeta.content = config.backgroundHex;

  final flutterThemeMeta = web.document.querySelector('#flutterweb-theme');
  if (flutterThemeMeta != null && flutterThemeMeta.isA<web.HTMLMetaElement>()) {
    (flutterThemeMeta as web.HTMLMetaElement).content = config.backgroundHex;
  }

  final existingColorSchemeMeta =
      web.document.querySelector('meta[name="color-scheme"]');
  final web.HTMLMetaElement colorSchemeMeta;
  if (existingColorSchemeMeta != null &&
      existingColorSchemeMeta.isA<web.HTMLMetaElement>()) {
    colorSchemeMeta = existingColorSchemeMeta as web.HTMLMetaElement;
  } else {
    colorSchemeMeta = web.HTMLMetaElement()..name = 'color-scheme';
    head.appendChild(colorSchemeMeta);
  }
  colorSchemeMeta.content = config.colorScheme;

  final appleStatusBarMeta = web.document
      .querySelector('meta[name="apple-mobile-web-app-status-bar-style"]');
  if (appleStatusBarMeta != null &&
      appleStatusBarMeta.isA<web.HTMLMetaElement>()) {
    (appleStatusBarMeta as web.HTMLMetaElement).content =
        config.appleStatusBarStyle;
  }
}
