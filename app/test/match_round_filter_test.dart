import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:roboref/core/utils/match_utils.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/matches/state/match_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

Matche _match(String name) => Matche(
      matchId: name,
      sku: 'TEST-SKU',
      divisionId: 1,
      name: name,
      redTeamsJson: '[]',
      blueTeamsJson: '[]',
    );

void main() {
  group('getMatchRoundType', () {
    test('classifies practice, qualification and elimination rounds', () {
      expect(getMatchRoundType('Practice 1'), MatchRoundType.practice);
      expect(getMatchRoundType('Qualification 12'), MatchRoundType.qualification);
      expect(getMatchRoundType('Teamwork 3'), MatchRoundType.qualification);
      expect(getMatchRoundType('R16 1-1'), MatchRoundType.finals);
      expect(getMatchRoundType('QF 2-1'), MatchRoundType.finals);
      expect(getMatchRoundType('SF 1-2'), MatchRoundType.finals);
      expect(getMatchRoundType('Finals 1-1'), MatchRoundType.finals);
      expect(getMatchRoundType('Qualification 4 (Old schedule)'), MatchRoundType.qualification);
      expect(getMatchRoundType('Something odd'), isNull);
      expect(getMatchRoundType(''), isNull);
    });
  });

  group('MatchScheduleScreen round filter', () {
    late SharedPreferences prefs;
    late AppDatabase testDb;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues({'current_sku': 'TEST-SKU'});
      prefs = await SharedPreferences.getInstance();
      testDb = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    });

    tearDown(() async {
      await testDb.close();
    });

    Future<void> pumpScreen(WidgetTester tester, List<Matche> matches) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(matches)),
          ],
          child: const MaterialApp(home: MatchScheduleScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    final allFilter = find.byKey(const ValueKey('match_round_filter_all'));
    final practiceFilter = find.byKey(const ValueKey('match_round_filter_practice'));
    final qualFilter = find.byKey(const ValueKey('match_round_filter_qualification'));
    final finalsFilter = find.byKey(const ValueKey('match_round_filter_finals'));

    testWidgets('hides the filter when there are no matches', (tester) async {
      await pumpScreen(tester, []);
      expect(allFilter, findsNothing);
    });

    testWidgets('hides the filter when only one match type exists', (tester) async {
      await pumpScreen(tester, [_match('Qualification 1'), _match('Qualification 2')]);
      expect(allFilter, findsNothing);
      expect(qualFilter, findsNothing);
    });

    testWidgets('only shows options for match types that exist and filters the list', (tester) async {
      await pumpScreen(tester, [
        _match('Qualification 1'),
        _match('Qualification 2'),
        _match('QF 1-1'),
        _match('Finals 1-1'),
      ]);

      expect(allFilter, findsOneWidget);
      expect(practiceFilter, findsNothing);
      expect(qualFilter, findsOneWidget);
      expect(finalsFilter, findsOneWidget);

      final colorScheme = Theme.of(tester.element(find.byType(MatchScheduleScreen))).colorScheme;
      final allChip = tester.widget<FilterChip>(allFilter);
      expect(allChip.selectedColor, colorScheme.primaryContainer);
      expect(allChip.backgroundColor, colorScheme.surfaceContainerHighest.withValues(alpha: 0.6));
      expect(allChip.labelStyle?.fontSize, 12);

      expect(find.text('Q 1'), findsOneWidget);
      expect(find.text('F 1-1'), findsOneWidget);

      await tester.tap(finalsFilter);
      await tester.pumpAndSettle();
      expect(find.text('Q 1'), findsNothing);
      expect(find.text('QF 1-1'), findsOneWidget);
      expect(find.text('F 1-1'), findsOneWidget);

      await tester.tap(qualFilter);
      await tester.pumpAndSettle();
      expect(find.text('Q 1'), findsOneWidget);
      expect(find.text('Q 2'), findsOneWidget);
      expect(find.text('F 1-1'), findsNothing);

      await tester.tap(allFilter);
      await tester.pumpAndSettle();
      expect(find.text('Q 1'), findsOneWidget);
      expect(find.text('F 1-1'), findsOneWidget);
    });
  });
}
