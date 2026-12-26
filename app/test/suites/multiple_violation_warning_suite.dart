import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/utils/violation_warning_utils.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/l10n/app_localizations.dart';

IncidentNote _buildNote({
  required String id,
  required String teamNumber,
  required String severity,
  String? matchId = 'Q 12',
  String sku = 'RE-V5RC-26-4487',
  String notes = 'Note text',
  bool isDeleted = false,
  List<String> ruleCodes = const ['<SG1>'],
}) {
  return IncidentNote(
    id: id,
    sku: sku,
    teamNumber: teamNumber,
    matchId: matchId,
    ruleCodesJson: jsonEncode(ruleCodes),
    severity: severity,
    notes: notes,
    refereeName: 'Ref A',
    deviceId: 'dev-a',
    createdAt: 1000,
    updatedAt: 1000,
    editHistoryJson: '[]',
    photoIdsJson: '[]',
    reportsJson: '[]',
    forJudges: false,
    isDeleted: isDeleted,
    version: 0,
    isSynced: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('violation_warning_utils unit tests', () {
    test('isViolationSeverity matches only minor and major', () {
      expect(isViolationSeverity('minor'), isTrue);
      expect(isViolationSeverity('MAJOR'), isTrue);
      expect(isViolationSeverity('  Minor '), isTrue);
      expect(isViolationSeverity('general'), isFalse);
      expect(isViolationSeverity('inspection'), isFalse);
      expect(isViolationSeverity('disabled'), isFalse);
      expect(isViolationSeverity(''), isFalse);
    });

    test('normalizeMatchKeyForComparison normalizes variants and preserves old schedule', () {
      expect(normalizeMatchKeyForComparison(null), '');
      expect(normalizeMatchKeyForComparison('   '), '');
      expect(
        normalizeMatchKeyForComparison('Q12'),
        normalizeMatchKeyForComparison('Q 12'),
      );
      expect(
        normalizeMatchKeyForComparison('Q12'),
        normalizeMatchKeyForComparison('Qualification 12'),
      );
      expect(
        normalizeMatchKeyForComparison('Q12'),
        normalizeMatchKeyForComparison('Qual #12'),
      );
      expect(
        normalizeMatchKeyForComparison('Q 12 (Old schedule)'),
        isNot(equals(normalizeMatchKeyForComparison('Q 12'))),
      );
    });

    test('evaluateSameMatchViolationConflict returns none for empty, non-violation, non-matching, or different-rule inputs', () {
      final existing = [
        _buildNote(id: 'n1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']),
        _buildNote(id: 'n2', teamNumber: '1114A', matchId: null, severity: 'minor', ruleCodes: ['<SG1>']),
        _buildNote(id: 'n3', teamNumber: '1114A', matchId: 'Q 13', severity: 'major', isDeleted: true, ruleCodes: ['<SG1>']),
        _buildNote(id: 'n4', teamNumber: '1114A', matchId: 'Q 14', severity: 'general', ruleCodes: ['<SG1>']),
        _buildNote(id: 'n5', teamNumber: '1114A', matchId: 'Q 14', severity: 'inspection', ruleCodes: ['<SG1>']),
        _buildNote(id: 'n6', teamNumber: '1114A', matchId: 'Q 14', severity: 'disabled', ruleCodes: ['<SG1>']),
        _buildNote(id: 'n7', teamNumber: '1114A', matchId: 'Q 15', severity: 'minor', ruleCodes: const []),
      ];

      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: const [],
          teamNumber: '1114A',
          matchId: 'Q 12',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '   ',
          matchId: 'Q 12',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: null,
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: '   ',
          pendingSeverity: 'minor',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      for (final nonViolation in ['general', 'inspection', 'disabled']) {
        expect(
          evaluateSameMatchViolationConflict(
            existingNotes: existing,
            teamNumber: '1114A',
            matchId: 'Q 12',
            pendingSeverity: nonViolation,
            pendingRuleCodes: const ['<SG1>'],
          ).hasConflict,
          isFalse,
        );
      }
      // Different rule on same team and match
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 12',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<GG2>'],
        ).hasConflict,
        isFalse,
      );
      // Empty pending rule codes
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 12',
          pendingSeverity: 'major',
          pendingRuleCodes: const [],
        ).hasConflict,
        isFalse,
      );
      // Existing note has empty rule codes
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 15',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 14',
          pendingSeverity: 'minor',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 13',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '2056A',
          matchId: 'Q 12',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: existing,
          teamNumber: '1114A',
          matchId: 'Q 12 (Old schedule)',
          pendingSeverity: 'major',
          pendingRuleCodes: const ['<SG1>'],
        ).hasConflict,
        isFalse,
      );
    });

    test('evaluateSameMatchViolationConflict detects same-rule mixed, duplicate, overlap, and both existing', () {
      // Prior minor + pending major across match format variations, team case, and rule format (<sg1> vs SG1)
      final mixedMajor = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Qualification 12', severity: 'minor', ruleCodes: ['<sg1>']),
        ],
        teamNumber: '1114a',
        matchId: 'Q12',
        pendingSeverity: 'major',
        pendingRuleCodes: const ['SG1'],
      );
      expect(
        mixedMajor,
        const SameMatchViolationConflict(
          kind: MatchViolationConflictKind.mixedMajorAndMinor,
          teamNumber: '1114A',
          matchDisplayName: 'Q 12',
          pendingSeverity: 'major',
          existingMinorCount: 1,
          existingMajorCount: 0,
          conflictingRuleCodes: ['SG1'],
        ),
      );
      expect(mixedMajor.formattedRuleCodes, 'SG1');

      // Prior major + pending minor
      final mixedMinor = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'mj1', teamNumber: '1114A', matchId: 'Q 12', severity: 'major', ruleCodes: ['<SG1>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
      );
      expect(mixedMinor.kind, MatchViolationConflictKind.mixedMajorAndMinor);
      expect(mixedMinor.existingMinorCount, 0);
      expect(mixedMinor.existingMajorCount, 1);
      expect(mixedMinor.conflictingRuleCodes, ['SG1']);

      // Multi-rule overlap counts a single note once and reports only overlapping rule(s)
      final multiOverlap = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'o1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>', '<SG2>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'major',
        pendingRuleCodes: const ['<SG2>', '<GG4>'],
      );
      expect(multiOverlap.existingMinorCount, 1);
      expect(multiOverlap.conflictingRuleCodes, ['SG2']);

      final singleNoteTwoOverlaps = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'o2', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG2>', '<SG1>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'major',
        pendingRuleCodes: const ['<SG2>', '<SG1>'],
      );
      expect(singleNoteTwoOverlaps.existingMinorCount, 1);
      expect(singleNoteTwoOverlaps.conflictingRuleCodes, ['SG1', 'SG2']);
      expect(singleNoteTwoOverlaps.formattedRuleCodes, 'SG1, SG2');

      // Duplicate minor (1 and 2 existing)
      final dupMinor2 = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']),
          _buildNote(id: 'm2', teamNumber: '1114A', matchId: 'Qual #12', severity: 'minor', ruleCodes: ['SG1']),
          _buildNote(id: 'm3', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<GG2>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
      );
      expect(dupMinor2.kind, MatchViolationConflictKind.duplicateMinor);
      expect(dupMinor2.existingMinorCount, 2);
      expect(dupMinor2.conflictingRuleCodes, ['SG1']);

      // Duplicate major (2 existing)
      final dupMajor2 = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'mj1', teamNumber: '1114A', matchId: 'Q 12', severity: 'major', ruleCodes: ['<SG1>']),
          _buildNote(id: 'mj2', teamNumber: '1114A', matchId: 'Q12', severity: 'major', ruleCodes: ['<SG1>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'major',
        pendingRuleCodes: const ['<SG1>'],
      );
      expect(dupMajor2.kind, MatchViolationConflictKind.duplicateMajor);
      expect(dupMajor2.existingMajorCount, 2);

      // Both minor and major existing for same rule
      final bothExisting = evaluateSameMatchViolationConflict(
        existingNotes: [
          _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']),
          _buildNote(id: 'mj1', teamNumber: '1114A', matchId: 'Q 12', severity: 'major', ruleCodes: ['<SG1>']),
        ],
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
      );
      expect(bothExisting.kind, MatchViolationConflictKind.mixedMajorAndMinor);
      expect(bothExisting.existingMinorCount, 1);
      expect(bothExisting.existingMajorCount, 1);
      expect(bothExisting.existingViolationCount, 2);
      expect(bothExisting.conflictingRuleCodes, ['SG1']);
    });

    test('evaluateSameMatchViolationConflict handles editing note rules', () {
      final minor1 = _buildNote(id: 'e1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']);
      final minor2 = _buildNote(id: 'e2', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']);
      final minorGg2 = _buildNote(id: 'e3', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<GG2>']);
      final general1 = _buildNote(id: 'g1', teamNumber: '1114A', matchId: 'Q 12', severity: 'general', ruleCodes: ['<SG1>']);
      final otherTeamMinor = _buildNote(id: 'o1', teamNumber: '2056A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']);
      final allNotes = [minor1, minor2, minorGg2, general1, otherTeamMinor];

      // Unchanged (team, match, severity, rules) -> none even though minor2 exists
      expect(
        evaluateSameMatchViolationConflict(
          existingNotes: allNotes,
          teamNumber: '1114A',
          matchId: 'Qualification 12',
          pendingSeverity: 'minor',
          pendingRuleCodes: const ['<SG1>'],
          editingNote: minor1,
        ).hasConflict,
        isFalse,
      );

      // Adding a newly conflicting rule (<GG2>) to minor1 warns for GG2 only
      final addedCollidingRule = evaluateSameMatchViolationConflict(
        existingNotes: allNotes,
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>', '<GG2>'],
        editingNote: minor1,
      );
      expect(addedCollidingRule.kind, MatchViolationConflictKind.duplicateMinor);
      expect(addedCollidingRule.existingMinorCount, 1);
      expect(addedCollidingRule.conflictingRuleCodes, ['GG2']);

      // Changing general -> minor collides with minor1 & minor2
      final generalToMinor = evaluateSameMatchViolationConflict(
        existingNotes: allNotes,
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
        editingNote: general1,
      );
      expect(generalToMinor.kind, MatchViolationConflictKind.duplicateMinor);
      expect(generalToMinor.existingMinorCount, 2);

      // Changing minor1 -> major collides with minor2 (excludes minor1 itself)
      final minorToMajor = evaluateSameMatchViolationConflict(
        existingNotes: allNotes,
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'major',
        pendingRuleCodes: const ['<SG1>'],
        editingNote: minor1,
      );
      expect(minorToMajor.kind, MatchViolationConflictKind.mixedMajorAndMinor);
      expect(minorToMajor.existingMinorCount, 1);

      // Changing match from Q 13 -> Q 12 on a minor collides with minor1 & minor2
      final matchMove = evaluateSameMatchViolationConflict(
        existingNotes: allNotes,
        teamNumber: '1114A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
        editingNote: _buildNote(id: 'e4', teamNumber: '1114A', matchId: 'Q 13', severity: 'minor', ruleCodes: ['<SG1>']),
      );
      expect(matchMove.kind, MatchViolationConflictKind.duplicateMinor);
      expect(matchMove.existingMinorCount, 2);

      // Changing team into colliding team+match+rule
      final teamMove = evaluateSameMatchViolationConflict(
        existingNotes: allNotes,
        teamNumber: '2056A',
        matchId: 'Q 12',
        pendingSeverity: 'minor',
        pendingRuleCodes: const ['<SG1>'],
        editingNote: minor1,
      );
      expect(teamMove.kind, MatchViolationConflictKind.duplicateMinor);
      expect(teamMove.existingMinorCount, 1);
    });
  });

  group('AddIncidentSheet multiple violation warning dialog', () {
    late AppDatabase testDb;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
        'referee_name': 'Head Referee Jane',
        'device_id': 'test-device-uuid',
        'server_url': 'http://127.0.0.1:8080',
      });
      prefs = await SharedPreferences.getInstance();
      testDb = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );
    });

    tearDown(() async {
      await testDb.close();
    });

    Future<void> pumpSheetInHost(
      WidgetTester tester, {
      String? initialTeam,
      String? initialMatch,
      IncidentNote? existingNote,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => AddIncidentSheet(
                          initialTeam: initialTeam,
                          initialMatch: initialMatch,
                          existingNote: existingNote,
                        ),
                      );
                    },
                    child: const Text('Open Sheet'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();
    }

    Future<void> teardownSheet(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('warns when adding major after minor for same rule on same match (Q 12 vs Q12), Cancel blocks, Save Anyway saves', (tester) async {
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']).toCompanion(false),
          );

      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q12');
      await tester.tap(find.text('Major'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
      expect(find.text('Multiple Violations in Same Match'), findsOneWidget);
      expect(
        find.text('Team 1114A already has a Minor violation for SG1 logged for Q 12. Are you sure you want to save this Major violation?'),
        findsOneWidget,
      );

      // Cancel keeps AddIncidentSheet open and does not save
      await tester.tap(find.byKey(const ValueKey('multiple_violation_cancel_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect((await testDb.select(testDb.incidentNotes).get()).length, 1);

      // Save again -> Save Anyway saves note and closes sheet
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.byType(AddIncidentSheet), findsNothing);
      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 2);
      expect(notes.any((n) => n.severity == 'major'), isTrue);

      await teardownSheet(tester);
    });

    testWidgets('warns when adding minor after major for same rule on same match and saves on confirm', (tester) async {
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'mj1', teamNumber: '1114A', matchId: 'Q 12', severity: 'major', ruleCodes: ['<SG1>']).toCompanion(false),
          );

      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 12');
      await tester.tap(find.text('Minor'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
      expect(
        find.text('Team 1114A already has a Major violation for SG1 logged for Q 12. Are you sure you want to save this Minor violation?'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect((await testDb.select(testDb.incidentNotes).get()).length, 2);
      await teardownSheet(tester);
    });

    testWidgets('warns for duplicate minor and duplicate major violations for same rule on same match', (tester) async {
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']).toCompanion(false),
          );

      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 12');
      await tester.tap(find.text('Minor'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();
      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Team 1114A already has a Minor violation for SG1 logged for Q 12. Are you sure you want to save this Minor violation?'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect((await testDb.select(testDb.incidentNotes).get()).length, 2);

      // Now test duplicate major
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'mj1', teamNumber: '2056A', matchId: 'Q 15', severity: 'major', ruleCodes: ['<SG1>']).toCompanion(false),
          );
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '2056A');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'Q 15');
      await tester.tap(find.text('Major'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Team 2056A already has a Major violation for SG1 logged for Q 15. Are you sure you want to save this Major violation?'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect((await testDb.select(testDb.incidentNotes).get()).length, 4);

      await teardownSheet(tester);
    });

    testWidgets('saves without dialog for different rule, non-violations, different match, or no match; no rule shows required-rule error', (tester) async {
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'm1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']).toCompanion(false),
          );
      // Seed another note with <GG2> so both <SG1> and <GG2> appear directly as common rule chips
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'm-gg2', teamNumber: '9999Z', matchId: 'Q 1', severity: 'minor', ruleCodes: ['<GG2>']).toCompanion(false),
          );
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(id: 'm-nomatch', teamNumber: '1114A', matchId: null, severity: 'minor', ruleCodes: ['<SG1>']).toCompanion(false),
          );

      // 1. Different rule (<GG2>) on same team and match
      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 12');
      await tester.tap(find.text('Major'));
      await tester.tap(find.textContaining('<GG2>').first);
      await tester.pumpAndSettle();
      var saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      // 2. No rule selected on same team and match shows required-rule validation error instead of multiple violation dialog
      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 12');
      await tester.tap(find.text('Major'));
      await tester.pumpAndSettle();
      saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(AddIncidentSheet))).pop();
      await tester.pumpAndSettle();

      // 3. General / Inspection / Disabled on same match and rule
      for (final label in ['General', 'Inspection', 'Disabled']) {
        await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 12');
        await tester.tap(find.text(label));
        await tester.tap(find.textContaining('<SG1>').first);
        await tester.pumpAndSettle();
        saveBtn = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);
        expect(find.byType(AddIncidentSheet), findsNothing);
      }

      // 4. Same rule Minor on different match
      await pumpSheetInHost(tester, initialTeam: '1114A', initialMatch: 'Q 13');
      await tester.tap(find.text('Minor'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();
      saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);

      // 5. Same rule Minor with no match
      await pumpSheetInHost(tester, initialTeam: '1114A');
      await tester.tap(find.text('Minor'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();
      saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);

      expect((await testDb.select(testDb.incidentNotes).get()).length, 9);
      await teardownSheet(tester);
    });

    testWidgets('editing warns on severity change or adding colliding rule, while editing text only skips warning', (tester) async {
      final minor1 = _buildNote(id: 'e1', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']);
      final minor2 = _buildNote(id: 'e2', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<SG1>']);
      final minorGg2 = _buildNote(id: 'e3', teamNumber: '1114A', matchId: 'Q 12', severity: 'minor', ruleCodes: ['<GG2>']);
      final generalNote = _buildNote(id: 'g1', teamNumber: '1114A', matchId: 'Q 12', severity: 'general', ruleCodes: ['<SG1>']);
      await testDb.into(testDb.incidentNotes).insert(minor1.toCompanion(false));
      await testDb.into(testDb.incidentNotes).insert(minor2.toCompanion(false));
      await testDb.into(testDb.incidentNotes).insert(minorGg2.toCompanion(false));
      await testDb.into(testDb.incidentNotes).insert(generalNote.toCompanion(false));

      // 1. Editing text only on minor1 does NOT warn even though minor2 exists for <SG1>
      await pumpSheetInHost(tester, existingNote: minor1);
      await tester.enterText(
        find.widgetWithText(TextField, 'Describe details, warnings given, or match conditions...'),
        'Updated text only',
      );
      await tester.pumpAndSettle();
      var saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      // 2. Editing minor1 to add colliding rule <GG2> warns for GG2
      await pumpSheetInHost(tester, existingNote: minor1);
      await tester.tap(find.textContaining('<GG2>').first);
      await tester.pumpAndSettle();
      saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
      expect(
        find.text('Team 1114A already has a Minor violation for GG2 logged for Q 12. Are you sure you want to save this Minor violation?'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('multiple_violation_cancel_button')));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(AddIncidentSheet))).pop();
      await tester.pumpAndSettle();

      // 3. Editing generalNote -> major warns with plural count (2 Minor violations for SG1)
      await pumpSheetInHost(tester, existingNote: generalNote);
      await tester.tap(find.text('Major'));
      await tester.pumpAndSettle();
      saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
      expect(
        find.text('Team 1114A already has 2 Minor violations for SG1 logged for Q 12. Are you sure you want to save this Major violation?'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      final updated = await (testDb.select(testDb.incidentNotes)..where((t) => t.id.equals('g1'))).getSingle();
      expect(updated.severity, 'major');
      await teardownSheet(tester);
    });

    testWidgets('shows team-not-in-match dialog then multiple violation dialog when both apply', (tester) async {
      await testDb.into(testDb.matches).insert(
            MatchesCompanion(
              matchId: const Value('m-q12'),
              divisionId: const Value(1),
              sku: const Value('RE-V5RC-26-4487'),
              name: const Value('Q 12'),
              field: const Value('Field 1'),
              scheduledTime: const Value('09:30 AM'),
              redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
              blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
            ),
          );
      await testDb.into(testDb.incidentNotes).insert(
            _buildNote(
              id: 'm-9999z',
              teamNumber: '9999Z',
              matchId: 'Q 12',
              severity: 'minor',
              ruleCodes: ['<SG1>'],
            ).toCompanion(false),
          );

      await pumpSheetInHost(tester, initialTeam: '9999Z', initialMatch: 'Q 12');
      await tester.tap(find.text('Major'));
      await tester.tap(find.textContaining('<SG1>').first);
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // 1. Team-not-in-match dialog appears first
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsNothing);

      // 2. Confirming team-not-in-match proceeds to multiple violation dialog
      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_confirm_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);

      // 3. Confirming multiple violation saves the note and closes the sheet
      await tester.tap(find.byKey(const ValueKey('multiple_violation_confirm_button')));
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.byType(AddIncidentSheet), findsNothing);
      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 2);
      expect(notes.any((n) => n.teamNumber == '9999Z' && n.severity == 'major'), isTrue);

      await teardownSheet(tester);
    });
  });
}
