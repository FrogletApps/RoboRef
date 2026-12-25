import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roboref/features/home/screens/home_screen.dart';

import 'suites/accessibility_suite.dart' as accessibility_suite;
import 'suites/changelog_suite.dart' as changelog_suite;
import 'suites/collapsible_filters_suite.dart' as collapsible_filters_suite;
import 'suites/color_contrast_suite.dart' as color_contrast_suite;
import 'suites/csv_import_service_suite.dart' as csv_import_service_suite;
import 'suites/database_suite.dart' as database_suite;
import 'suites/debug_info_formatter_suite.dart' as debug_info_formatter_suite;
import 'suites/empty_state_icons_suite.dart' as empty_state_icons_suite;
import 'suites/environment_suite.dart' as environment_suite;
import 'suites/escalation_threshold_suite.dart' as escalation_threshold_suite;
import 'suites/event_cache_suite.dart' as event_cache_suite;
import 'suites/event_filters_suite.dart' as event_filters_suite;
import 'suites/event_regions_suite.dart' as event_regions_suite;
import 'suites/event_suite.dart' as event_suite;
import 'suites/experimental_features_suite.dart' as experimental_features_suite;
import 'suites/incident_controller_suite.dart' as incident_controller_suite;
import 'suites/incident_logger_tooltip_suite.dart' as incident_logger_tooltip_suite;
import 'suites/ios_info_plist_suite.dart' as ios_info_plist_suite;
import 'suites/l10n_suite.dart' as l10n_suite;
import 'suites/match_incident_suite.dart' as match_incident_suite;
import 'suites/match_round_filter_suite.dart' as match_round_filter_suite;
import 'suites/match_utils_suite.dart' as match_utils_suite;
import 'suites/photo_upload_suite.dart' as photo_upload_suite;
import 'suites/privacy_policy_suite.dart' as privacy_policy_suite;
import 'suites/referee_name_resolution_suite.dart' as referee_name_resolution_suite;
import 'suites/routing_suite.dart' as routing_suite;
import 'suites/rules_suite.dart' as rules_suite;
import 'suites/server_info_sanitizer_suite.dart' as server_info_sanitizer_suite;
import 'suites/settings_suite.dart' as settings_suite;
import 'suites/share_screen_suite.dart' as share_screen_suite;
import 'suites/share_suite.dart' as share_suite;
import 'suites/sku_suite.dart' as sku_suite;
import 'suites/sync_polling_suite.dart' as sync_polling_suite;
import 'suites/team_list_screen_suite.dart' as team_list_screen_suite;
import 'suites/team_utils_suite.dart' as team_utils_suite;
import 'suites/text_scaling_suite.dart' as text_scaling_suite;
import 'suites/theme_suite.dart' as theme_suite;
import 'suites/touch_target_sizes_suite.dart' as touch_target_sizes_suite;
import 'suites/ugc_safeguards_suite.dart' as ugc_safeguards_suite;
import 'suites/vex_events_client_suite.dart' as vex_events_client_suite;
import 'suites/widget_suite.dart' as widget_suite;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    HomeScreen.resetDeepLinkCheckForTesting();
  });

  // Note: test/screen_reader_semantics_test.dart is intentionally kept standalone
  // per AGENTS.md so `flutter test test/screen_reader_semantics_test.dart` runs directly.
  group('accessibility_suite', accessibility_suite.main);
  group('changelog_suite', changelog_suite.main);
  group('collapsible_filters_suite', collapsible_filters_suite.main);
  group('color_contrast_suite', color_contrast_suite.main);
  group('csv_import_service_suite', csv_import_service_suite.main);
  group('database_suite', database_suite.main);
  group('debug_info_formatter_suite', debug_info_formatter_suite.main);
  group('empty_state_icons_suite', empty_state_icons_suite.main);
  group('environment_suite', environment_suite.main);
  group('escalation_threshold_suite', escalation_threshold_suite.main);
  group('event_cache_suite', event_cache_suite.main);
  group('event_filters_suite', event_filters_suite.main);
  group('event_regions_suite', event_regions_suite.main);
  group('event_suite', event_suite.main);
  group('experimental_features_suite', experimental_features_suite.main);
  group('incident_controller_suite', incident_controller_suite.main);
  group('incident_logger_tooltip_suite', incident_logger_tooltip_suite.main);
  group('ios_info_plist_suite', ios_info_plist_suite.main);
  group('l10n_suite', l10n_suite.main);
  group('match_incident_suite', match_incident_suite.main);
  group('match_round_filter_suite', match_round_filter_suite.main);
  group('match_utils_suite', match_utils_suite.main);
  group('photo_upload_suite', photo_upload_suite.main);
  group('privacy_policy_suite', privacy_policy_suite.main);
  group('referee_name_resolution_suite', referee_name_resolution_suite.main);
  group('routing_suite', routing_suite.main);
  group('rules_suite', rules_suite.main);
  group('server_info_sanitizer_suite', server_info_sanitizer_suite.main);
  group('settings_suite', settings_suite.main);
  group('share_screen_suite', share_screen_suite.main);
  group('share_suite', share_suite.main);
  group('sku_suite', sku_suite.main);
  group('sync_polling_suite', sync_polling_suite.main);
  group('team_list_screen_suite', team_list_screen_suite.main);
  group('team_utils_suite', team_utils_suite.main);
  group('text_scaling_suite', text_scaling_suite.main);
  group('theme_suite', theme_suite.main);
  group('touch_target_sizes_suite', touch_target_sizes_suite.main);
  group('ugc_safeguards_suite', ugc_safeguards_suite.main);
  group('vex_events_client_suite', vex_events_client_suite.main);
  group('widget_suite', widget_suite.main);
}
