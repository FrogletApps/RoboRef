import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:roboref/core/utils/match_utils.dart';
import 'package:roboref/database/app_database.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
    await initializeDateFormatting('en_GB');
  });

  group('getMatchRoundOrder', () {
    test('identifies Practice matches', () {
      expect(getMatchRoundOrder('Practice 1'), 1);
      expect(getMatchRoundOrder('Practice #10'), 1);
      expect(getMatchRoundOrder('Prac 1'), 1);
      expect(getMatchRoundOrder('P 1'), 1);
      expect(getMatchRoundOrder('P1'), 1);
      expect(getMatchRoundOrder('P-1'), 1);
      expect(getMatchRoundOrder('P_1'), 1);
      expect(getMatchRoundOrder('P#1'), 1);
    });

    test('identifies Qualification matches', () {
      expect(getMatchRoundOrder('Qualification 1'), 2);
      expect(getMatchRoundOrder('Qualifier 10'), 2);
      expect(getMatchRoundOrder('Quals 1'), 2);
      expect(getMatchRoundOrder('Qual 1'), 2);
      expect(getMatchRoundOrder('Q 1'), 2);
      expect(getMatchRoundOrder('Q1'), 2);
      expect(getMatchRoundOrder('Q-1'), 2);
      expect(getMatchRoundOrder('Q#1'), 2);
      expect(getMatchRoundOrder('Q 10'), 2);
    });

    test('identifies Round of 16 matches', () {
      expect(getMatchRoundOrder('Round of 16 1-1'), 3);
      expect(getMatchRoundOrder('Round of Sixteen 1-1'), 3);
      expect(getMatchRoundOrder('RO16 1-1'), 3);
      expect(getMatchRoundOrder('R16 1-1'), 3);
      expect(getMatchRoundOrder('R16-1'), 3);
      expect(getMatchRoundOrder('R16 #1'), 3);
    });

    test('identifies Quarterfinals matches', () {
      expect(getMatchRoundOrder('Quarterfinal 1-1'), 4);
      expect(getMatchRoundOrder('Quarterfinals 1-1'), 4);
      expect(getMatchRoundOrder('Quarter-final 1-1'), 4);
      expect(getMatchRoundOrder('QF 1-1'), 4);
      expect(getMatchRoundOrder('QF1-1'), 4);
      expect(getMatchRoundOrder('QF #1'), 4);
      expect(getMatchRoundOrder('QTR 1'), 4);
    });

    test('identifies Semifinals matches', () {
      expect(getMatchRoundOrder('Semifinal 1-1'), 5);
      expect(getMatchRoundOrder('Semifinals 1-1'), 5);
      expect(getMatchRoundOrder('Semi-final 1-1'), 5);
      expect(getMatchRoundOrder('SF 1-1'), 5);
      expect(getMatchRoundOrder('SF1-1'), 5);
      expect(getMatchRoundOrder('SF #1'), 5);
    });

    test('identifies Finals matches', () {
      expect(getMatchRoundOrder('Final 1-1'), 6);
      expect(getMatchRoundOrder('Finals 1-1'), 6);
      expect(getMatchRoundOrder('Finals 1-2'), 6);
      expect(getMatchRoundOrder('Finals 1-10'), 6);
      expect(getMatchRoundOrder('Finals 1'), 6);
      expect(getMatchRoundOrder('F 1-1'), 6);
      expect(getMatchRoundOrder('F1-1'), 6);
      expect(getMatchRoundOrder('F1'), 6);
      expect(getMatchRoundOrder('F 1'), 6);
      expect(getMatchRoundOrder('F#1'), 6);
      expect(getMatchRoundOrder('1-1'), 6);
      expect(getMatchRoundOrder('1-2'), 6);
      expect(getMatchRoundOrder('1-10'), 6);
      expect(getMatchRoundOrder('#1-1'), 6);
      expect(getMatchRoundOrder('Match 1-1'), 6);
      expect(getMatchRoundOrder('M 1-1'), 6);
    });

    test('identifies Round Robin and Top N matches', () {
      expect(getMatchRoundOrder('Round Robin 1-1'), 7);
      expect(getMatchRoundOrder('RR 1-1'), 7);
      expect(getMatchRoundOrder('Top 8 1-1'), 7);
    });

    test('handles unknown or empty match names', () {
      expect(getMatchRoundOrder(''), 99);
      expect(getMatchRoundOrder(null), 99);
      expect(getMatchRoundOrder('Custom Exhibition 1'), 99);
    });
  });

  group('compareMatchNames', () {
    test('sorts qualification matches in natural numeric order (1-9 before 10-99, 1 NOT followed by 10)', () {
      final quals = [
        'Q10',
        'Q1',
        'Q100',
        'Q2',
        'Q20',
        'Q9',
        'Q3',
        'Q11',
      ];
      quals.sort(compareMatchNames);
      expect(quals, [
        'Q1',
        'Q2',
        'Q3',
        'Q9',
        'Q10',
        'Q11',
        'Q20',
        'Q100',
      ]);
    });

    test('sorts practice matches before qualification matches and in numeric order', () {
      final matches = [
        'Q1',
        'Practice 10',
        'Practice 1',
        'Q2',
        'Practice 2',
      ];
      matches.sort(compareMatchNames);
      expect(matches, [
        'Practice 1',
        'Practice 2',
        'Practice 10',
        'Q1',
        'Q2',
      ]);
    });

    test('sorts elimination rounds in chronological order: R16 -> QF -> SF -> Finals', () {
      final elims = [
        'Finals 1-1',
        'SF 1-1',
        'QF 1-1',
        'R16 1-1',
        'QF 2-1',
        'Finals 1-2',
        'SF 2-1',
        'R16 2-1',
      ];
      elims.sort(compareMatchNames);
      expect(elims, [
        'R16 1-1',
        'R16 2-1',
        'QF 1-1',
        'QF 2-1',
        'SF 1-1',
        'SF 2-1',
        'Finals 1-1',
        'Finals 1-2',
      ]);
    });

    test('sorts multi-part elimination match numbers correctly (instance and matchnum)', () {
      final qfs = [
        'QF 10-1',
        'QF 1-2',
        'QF 2-1',
        'QF 1-1',
        'QF 4-1',
      ];
      qfs.sort(compareMatchNames);
      expect(qfs, [
        'QF 1-1',
        'QF 1-2',
        'QF 2-1',
        'QF 4-1',
        'QF 10-1',
      ]);
    });

    test('sorts complete mixed tournament match schedule in chronological order', () {
      final tournament = [
        'Finals 1-1',
        'Q10',
        'Practice 2',
        'QF 2-1',
        'Q1',
        'SF 1-1',
        'Practice 1',
        'R16 1-1',
        'Q2',
        'QF 1-1',
        'Q9',
        'Practice 10',
        'Finals 1-2',
      ];
      tournament.sort(compareMatchNames);
      expect(tournament, [
        'Practice 1',
        'Practice 2',
        'Practice 10',
        'Q1',
        'Q2',
        'Q9',
        'Q10',
        'R16 1-1',
        'QF 1-1',
        'QF 2-1',
        'SF 1-1',
        'Finals 1-1',
        'Finals 1-2',
      ]);
    });

    test('sorts VEX IQ matches in chronological order: qualification matches first, then finals matches (1-1 onwards)', () {
      final vexiqMatches = [
        'Finals 1-5',
        'Q10',
        'Finals 1-1',
        'Q1',
        'Finals 1-10',
        'Q2',
        'Finals 1-2',
        'Q20',
        'Finals 1-9',
        'Q9',
        'Q100',
        'Finals 1-3',
        'Finals 1-4',
      ];
      vexiqMatches.sort(compareMatchNames);
      expect(vexiqMatches, [
        'Q1',
        'Q2',
        'Q9',
        'Q10',
        'Q20',
        'Q100',
        'Finals 1-1',
        'Finals 1-2',
        'Finals 1-3',
        'Finals 1-4',
        'Finals 1-5',
        'Finals 1-9',
        'Finals 1-10',
      ]);
    });

    test('sorts VEX IQ finals matches in natural numeric sequence (1-1 before 1-2 before 1-10)', () {
      final finals = [
        'Finals 1-10',
        'Finals 1-2',
        'Finals 1-1',
        'Finals 1-11',
        'Finals 1-3',
        'Finals 1-9',
      ];
      finals.sort(compareMatchNames);
      expect(finals, [
        'Finals 1-1',
        'Finals 1-2',
        'Finals 1-3',
        'Finals 1-9',
        'Finals 1-10',
        'Finals 1-11',
      ]);
    });

    test('sorts standalone match notation (1-1 onwards) after qualification matches', () {
      final matches = [
        '1-2',
        'Q10',
        '1-1',
        'Q1',
        '1-10',
        'Q2',
      ];
      matches.sort(compareMatchNames);
      expect(matches, [
        'Q1',
        'Q2',
        'Q10',
        '1-1',
        '1-2',
        '1-10',
      ]);
    });
  });

  group('compareMatches', () {
    test('sorts Drift Matche records by division, round, and match number', () {
      const sku = 'RE-V5RC-24-1234';
      final matches = [
        const Matche(
          matchId: 'm-f1',
          sku: sku,
          divisionId: 1,
          name: 'Finals 1-1',
          redTeamsJson: '[]',
          blueTeamsJson: '[]',
        ),
        const Matche(
          matchId: 'm-q10',
          sku: sku,
          divisionId: 1,
          name: 'Q10',
          redTeamsJson: '[]',
          blueTeamsJson: '[]',
        ),
        const Matche(
          matchId: 'm-q1',
          sku: sku,
          divisionId: 1,
          name: 'Q1',
          redTeamsJson: '[]',
          blueTeamsJson: '[]',
        ),
        const Matche(
          matchId: 'm-p1',
          sku: sku,
          divisionId: 1,
          name: 'Practice 1',
          redTeamsJson: '[]',
          blueTeamsJson: '[]',
        ),
        const Matche(
          matchId: 'm-d2-q1',
          sku: sku,
          divisionId: 2,
          name: 'Q1',
          redTeamsJson: '[]',
          blueTeamsJson: '[]',
        ),
      ];

      matches.sort(compareMatches);

      expect(matches.map((m) => '${m.divisionId}:${m.name}').toList(), [
        '1:Practice 1',
        '1:Q1',
        '1:Q10',
        '1:Finals 1-1',
        '2:Q1',
      ]);
    });
  });

  group('normalizeMatchName', () {
    test('normalizes VEX IQ Teamwork match names into Qualification and Finals', () {
      expect(normalizeMatchName('Teamwork 1'), 'Qualification 1');
      expect(normalizeMatchName('Teamwork 12'), 'Qualification 12');
      expect(normalizeMatchName('Teamwork #5'), 'Qualification 5');
      expect(normalizeMatchName('Teamwork Match 3'), 'Qualification 3');
      expect(normalizeMatchName('Teamwork Finals 1-1'), 'Finals 1-1');
      expect(normalizeMatchName('Teamwork Finals #1-5'), 'Finals 1-5');
      expect(normalizeMatchName('Teamwork Final 1-1'), 'Finals 1-1');
    });

    test('normalizes generic Match names into Qualification and Finals', () {
      expect(normalizeMatchName('Match 1'), 'Qualification 1');
      expect(normalizeMatchName('Match 42'), 'Qualification 42');
      expect(normalizeMatchName('Match 1-1'), 'Finals 1-1');
      expect(normalizeMatchName('Match 1-5'), 'Finals 1-5');
    });

    test('normalizes V5RC Qual and Finals match names consistently', () {
      expect(normalizeMatchName('Qual #1'), 'Qualification 1');
      expect(normalizeMatchName('Qual 1'), 'Qualification 1');
      expect(normalizeMatchName('Quals 1'), 'Qualification 1');
      expect(normalizeMatchName('Q 1'), 'Qualification 1');
      expect(normalizeMatchName('Q1'), 'Qualification 1');
      expect(normalizeMatchName('Qualification 1'), 'Qualification 1');
      expect(normalizeMatchName('Finals #1-1'), 'Finals 1-1');
      expect(normalizeMatchName('Final 1-1'), 'Finals 1-1');
      expect(normalizeMatchName('F 1-1'), 'Finals 1-1');
      expect(normalizeMatchName('F1-1'), 'Finals 1-1');
      expect(normalizeMatchName('1-1'), 'Finals 1-1');
      expect(normalizeMatchName('1-5'), 'Finals 1-5');
    });

    test('normalizes Elimination and Practice match names', () {
      expect(normalizeMatchName('Practice 1'), 'Practice 1');
      expect(normalizeMatchName('Prac 1'), 'Practice 1');
      expect(normalizeMatchName('P 1'), 'Practice 1');
      expect(normalizeMatchName('QF 1-1'), 'QF 1-1');
      expect(normalizeMatchName('SF 1-1'), 'SF 1-1');
      expect(normalizeMatchName('R16 1-1'), 'R16 1-1');
    });

    test('normalizes with explicit round and match metadata from RobotEvents API', () {
      expect(normalizeMatchName('Teamwork 1', round: 2, matchnum: 1), 'Qualification 1');
      expect(normalizeMatchName('Teamwork Finals 1-3', round: 5, instance: 1, matchnum: 3), 'Finals 1-3');
      expect(normalizeMatchName('Practice 2', round: 1, matchnum: 2), 'Practice 2');
      expect(normalizeMatchName('QF 1-1', round: 3, instance: 1, matchnum: 1), 'QF 1-1');
      expect(normalizeMatchName('SF 2-1', round: 4, instance: 2, matchnum: 1), 'SF 2-1');
    });
  });

  group('formatMatchShortName', () {
    test('formats qualification matches as Q 1, Q 42', () {
      expect(formatMatchShortName('Qualification 1'), 'Q 1');
      expect(formatMatchShortName('Qualification 42'), 'Q 42');
      expect(formatMatchShortName('Qual 1'), 'Q 1');
      expect(formatMatchShortName('Q1'), 'Q 1');
      expect(formatMatchShortName('Q 1'), 'Q 1');
      expect(formatMatchShortName('Teamwork 1'), 'Q 1');
      expect(formatMatchShortName('Match 1'), 'Q 1');
    });

    test('formats finals matches as F 1-1, F 1-2, F 1', () {
      expect(formatMatchShortName('Finals 1-1'), 'F 1-1');
      expect(formatMatchShortName('Finals 1-2'), 'F 1-2');
      expect(formatMatchShortName('Finals 1-10'), 'F 1-10');
      expect(formatMatchShortName('Final 1-1'), 'F 1-1');
      expect(formatMatchShortName('F 1-1'), 'F 1-1');
      expect(formatMatchShortName('F1-1'), 'F 1-1');
      expect(formatMatchShortName('1-1'), 'F 1-1');
      expect(formatMatchShortName('Teamwork Finals 1-1'), 'F 1-1');
      expect(formatMatchShortName('Finals 1'), 'F 1');
    });

    test('formats practice, elimination, and round robin matches', () {
      expect(formatMatchShortName('Practice 1'), 'P 1');
      expect(formatMatchShortName('Prac 1'), 'P 1');
      expect(formatMatchShortName('P 1'), 'P 1');
      expect(formatMatchShortName('P1'), 'P 1');
      expect(formatMatchShortName('R16 1-1'), 'R16 1-1');
      expect(formatMatchShortName('QF 1-1'), 'QF 1-1');
      expect(formatMatchShortName('SF 1-1'), 'SF 1-1');
    });
  });

  group('getMatchShortCode', () {
    test('produces compact short codes for match labels', () {
      expect(getMatchShortCode('Qualification 1'), 'Q1');
      expect(getMatchShortCode('Qualification 42'), 'Q42');
      expect(getMatchShortCode('Finals 1-1'), 'F1-1');
      expect(getMatchShortCode('Practice 1'), 'P1');
      expect(getMatchShortCode('QF 1-1'), 'QF 1-1');
      expect(getMatchShortCode('SF 1-1'), 'SF 1-1');
      expect(getMatchShortCode('R16 1-1'), 'R16 1-1');
    });
  });

  group('formatMatchScheduleDateTime', () {
    test('handles null, empty, and whitespace strings gracefully', () {
      final res1 = formatMatchScheduleDateTime(null);
      expect(res1.date, isNull);
      expect(res1.time, isNull);

      final res2 = formatMatchScheduleDateTime('');
      expect(res2.date, isNull);
      expect(res2.time, isNull);

      final res3 = formatMatchScheduleDateTime('   ');
      expect(res3.date, isNull);
      expect(res3.time, isNull);
    });

    test('parses ISO-8601 UTC timestamp and converts to local timezone and native format', () {
      const utcString = '2026-11-21T09:00:00Z';
      final localDt = DateTime.parse(utcString).toLocal();

      final usResult = formatMatchScheduleDateTime(
        utcString,
        locale: 'en_US',
        use24HourFormat: false,
      );
      expect(usResult.date, isNotNull);
      expect(usResult.date, contains('Nov'));
      expect(usResult.date, isNot(contains('2026')));
      expect(usResult.time, isNotNull);

      final gbResult = formatMatchScheduleDateTime(
        utcString,
        locale: 'en_GB',
        use24HourFormat: true,
      );
      expect(gbResult.date, contains('Nov'));
      expect(gbResult.date, isNot(contains('2026')));
      expect(gbResult.time, contains(':'));
      expect(gbResult.time, isNot(contains('AM')));
      expect(gbResult.time, isNot(contains('PM')));

      final expectedHour = localDt.hour.toString().padLeft(2, '0');
      final expectedMinute = localDt.minute.toString().padLeft(2, '0');
      expect(gbResult.time, '$expectedHour:$expectedMinute');
    });

    test('parses ISO-8601 with timezone offset and converts to local timezone', () {
      const offsetString = '2026-11-21T14:30:00-05:00';
      final localDt = DateTime.parse(offsetString).toLocal();

      final result = formatMatchScheduleDateTime(
        offsetString,
        locale: 'en_US',
        use24HourFormat: true,
      );

      final expectedHour = localDt.hour.toString().padLeft(2, '0');
      final expectedMinute = localDt.minute.toString().padLeft(2, '0');
      expect(result.time, '$expectedHour:$expectedMinute');
    });

    test('parses time-only string from CSV imports', () {
      final res12 = formatMatchScheduleDateTime(
        '09:00 AM',
        locale: 'en_US',
        use24HourFormat: false,
      );
      expect(res12.date, isNull);
      expect(res12.time, contains('9:00'));
      expect(res12.time, contains('AM'));

      final res24 = formatMatchScheduleDateTime(
        '09:00 AM',
        locale: 'en_GB',
        use24HourFormat: true,
      );
      expect(res24.date, isNull);
      expect(res24.time, '09:00');
    });

    test('falls back gracefully on unknown time string format', () {
      final res = formatMatchScheduleDateTime('TBD');
      expect(res.date, isNull);
      expect(res.time, 'TBD');
    });
  });

  group('Old schedule match utilities', () {
    test('detects, strips, and marks old schedule match names', () {
      expect(isOldScheduleMatch('Qualification 1'), isFalse);
      expect(isOldScheduleMatch('Qualification 1 (Old schedule)'), isTrue);
      expect(isOldScheduleMatch('Q1 (Old schedule)'), isTrue);
      expect(isOldScheduleMatch('Q 1 (old schedule)'), isTrue);

      expect(stripOldScheduleSuffix('Qualification 1 (Old schedule)'), 'Qualification 1');
      expect(stripOldScheduleSuffix('Q1 (Old schedule)'), 'Q1');
      expect(stripOldScheduleSuffix('Q 1'), 'Q 1');

      expect(markMatchAsOldSchedule('Qualification 1'), 'Qualification 1 (Old schedule)');
      expect(markMatchAsOldSchedule('Qualification 1 (Old schedule)'), 'Qualification 1 (Old schedule)');
    });

    test('normalizeMatchName, formatMatchShortName, and getMatchShortCode preserve (Old schedule) suffix', () {
      expect(normalizeMatchName('Q1 (Old schedule)'), 'Qualification 1 (Old schedule)');
      expect(normalizeMatchName('Qualification 1 (Old schedule)'), 'Qualification 1 (Old schedule)');
      expect(formatMatchShortName('Qualification 1 (Old schedule)'), 'Q 1 (Old schedule)');
      expect(formatMatchShortName('Q1 (Old schedule)'), 'Q 1 (Old schedule)');
      expect(getMatchShortCode('Qualification 1 (Old schedule)'), 'Q1 (Old schedule)');
      expect(getMatchShortCode('Q1 (Old schedule)'), 'Q1 (Old schedule)');
    });

    test('compareMatchNames sorts old schedule match immediately before the current match of the same number', () {
      final list = [
        'Qualification 2',
        'Qualification 1',
        'Qualification 1 (Old schedule)',
      ];
      list.sort(compareMatchNames);
      expect(list, [
        'Qualification 1 (Old schedule)',
        'Qualification 1',
        'Qualification 2',
      ]);
    });
  });

  group('Team schedule match utilities', () {
    Matche buildMatch({
      required String matchId,
      required String name,
      List<String>? red,
      List<String>? blue,
      String? redJson,
      String? blueJson,
      int divisionId = 1,
    }) {
      return Matche(
        matchId: matchId,
        sku: 'RE-V5RC-26-4487',
        divisionId: divisionId,
        name: name,
        redTeamsJson: redJson ?? (red != null ? '[${red.map((t) => '"$t"').join(',')}]' : '[]'),
        blueTeamsJson: blueJson ?? (blue != null ? '[${blue.map((t) => '"$t"').join(',')}]' : '[]'),
      );
    }

    test('parseMatchTeams decodes, trims, filters empty entries, sorts naturally, and handles malformed JSON', () {
      expect(parseMatchTeams('["1016X", " 96F ", "", "1A"]'), ['1A', '96F', '1016X']);
      expect(parseMatchTeams('not json'), isEmpty);
      expect(parseMatchTeams('{"team": "1A"}'), isEmpty);
      expect(parseMatchTeams('[]'), isEmpty);
    });

    test('matchIncludesTeam matches exact trimmed case-insensitive team numbers without substring false positives', () {
      final match = buildMatch(
        matchId: 'm1',
        name: 'Qualification 1',
        red: ['11A', ' 21A '],
        blue: ['101A', '1A'],
      );
      expect(matchIncludesTeam(match, '1A'), isTrue);
      expect(matchIncludesTeam(match, ' 1a '), isTrue);
      expect(matchIncludesTeam(match, '21a'), isTrue);
      expect(matchIncludesTeam(match, '999Z'), isFalse);
      expect(matchIncludesTeam(match, ''), isFalse);

      final substringTrap = buildMatch(
        matchId: 'm2',
        name: 'Qualification 2',
        red: ['11A', '21A'],
        blue: ['1AB', '101A'],
      );
      expect(matchIncludesTeam(substringTrap, '1A'), isFalse);

      final singleAlliance = buildMatch(
        matchId: 'm3',
        name: 'Teamwork 1',
        red: ['555A', '777B'],
        blue: [],
      );
      expect(matchIncludesTeam(singleAlliance, '555A'), isTrue);
      expect(matchIncludesTeam(singleAlliance, '999C'), isFalse);

      final malformed = buildMatch(
        matchId: 'm4',
        name: 'Qualification 4',
        redJson: 'corrupt',
        blueJson: 'corrupt',
      );
      expect(matchIncludesTeam(malformed, '1A'), isFalse);
    });

    test('filterMatchesForTeam returns only matching matches sorted chronologically', () {
      final matches = [
        buildMatch(matchId: 'f1', name: 'Finals 1-1', red: ['1A', '2A'], blue: ['3A', '4A']),
        buildMatch(matchId: 'other', name: 'Qualification 1', red: ['11A', '21A'], blue: ['3A', '4A']),
        buildMatch(matchId: 'q10', name: 'Qualification 10', red: ['5A', '6A'], blue: ['1a', '8A']),
        buildMatch(matchId: 'q2', name: 'Qualification 2', red: ['1A', '9A'], blue: ['10A', '11A']),
        buildMatch(matchId: 'p1', name: 'Practice 1', red: ['12A', '13A'], blue: ['14A', '1A']),
      ];

      final result = filterMatchesForTeam(matches, '1A');
      expect(result.map((m) => m.matchId).toList(), ['p1', 'q2', 'q10', 'f1']);
    });
  });

  group('validateTeamInMatch & match query matching', () {
    Matche buildMatch({
      required String matchId,
      required String name,
      List<String> red = const [],
      List<String> blue = const [],
      int divisionId = 1,
    }) {
      return Matche(
        matchId: matchId,
        sku: 'RE-V5RC-26-4487',
        divisionId: divisionId,
        name: name,
        redTeamsJson: '[${red.map((t) => '"$t"').join(',')}]',
        blueTeamsJson: '[${blue.map((t) => '"$t"').join(',')}]',
      );
    }

    final sampleMatches = [
      buildMatch(matchId: '1', name: 'Practice 1', red: ['100A', '101A'], blue: ['102A', '103A']),
      buildMatch(matchId: 'm_q1', name: 'Qualification 1', red: ['11A', '21A'], blue: ['31A', '41A']),
      buildMatch(matchId: 'm_q12', name: 'Qualification 12', red: ['1114A', '2056A'], blue: ['217A', '148A']),
      buildMatch(matchId: 'm_f1', name: 'Finals 1-1', red: ['1114A', '2056A'], blue: ['217A', '148A']),
      buildMatch(matchId: 'm_qf1', name: 'QF 1-1', red: ['1A', '2A'], blue: ['3A', '4A']),
    ];

    test('matches exact valid teams across normalized and abbreviated match formats', () {
      for (final query in ['Q12', 'Q 12', 'Qualification 12', 'Qual #12', '12', ' q 12 ']) {
        final result = validateTeamInMatch(
          matches: sampleMatches,
          teamNumber: '1114a',
          matchId: query,
        );
        expect(result.isMismatch, isFalse, reason: 'Expected valid match for query "$query"');
        expect(result.matchedMatches.map((m) => m.matchId).toList(), ['m_q12']);
        expect(result.assignedTeams, ['1114A', '2056A', '148A', '217A']);
      }

      expect(
        validateTeamInMatch(matches: sampleMatches, teamNumber: ' 103a ', matchId: 'P1').isMismatch,
        isFalse,
      );
      expect(
        validateTeamInMatch(matches: sampleMatches, teamNumber: '217A', matchId: 'F1-1').isMismatch,
        isFalse,
      );
      expect(
        validateTeamInMatch(matches: sampleMatches, teamNumber: '4A', matchId: 'QF 1-1').isMismatch,
        isFalse,
      );
    });

    test('detects mismatches with assigned teams and avoids substring false positives', () {
      final mismatch = validateTeamInMatch(
        matches: sampleMatches,
        teamNumber: '9999Z',
        matchId: 'Q 12',
      );
      expect(mismatch.isMismatch, isTrue);
      expect(mismatch.matchedMatches.length, 1);
      expect(mismatch.assignedTeams, ['1114A', '2056A', '148A', '217A']);

      // 1A must not substring-match 11A in Qualification 1
      final substringMismatch = validateTeamInMatch(
        matches: sampleMatches,
        teamNumber: '1A',
        matchId: 'Qualification 1',
      );
      expect(substringMismatch.isMismatch, isTrue);
      expect(substringMismatch.assignedTeams, ['11A', '21A', '31A', '41A']);
    });

    test('does not collide numeric matchId with user-entered match number', () {
      // Practice 1 has matchId: '1', but typing '1' means Qualification 1
      final matched = findMatchingMatches(sampleMatches, '1');
      expect(matched.map((m) => m.matchId).toList(), ['m_q1']);
      expect(
        validateTeamInMatch(matches: sampleMatches, teamNumber: '100A', matchId: '1').isMismatch,
        isTrue,
      );
      expect(
        validateTeamInMatch(matches: sampleMatches, teamNumber: '11A', matchId: '1').isMismatch,
        isFalse,
      );
    });

    test('enforces old-schedule vs current-schedule parity', () {
      final matchesWithOld = [
        buildMatch(matchId: 'old_q1', name: 'Qualification 1 (Old schedule)', red: ['1114A', '2056A'], blue: ['217A', '148A']),
        buildMatch(matchId: 'new_q1', name: 'Qualification 1', red: ['1114A', '9999Z'], blue: ['217A', '148A']),
      ];

      expect(
        validateTeamInMatch(matches: matchesWithOld, teamNumber: '2056A', matchId: 'Q 1').isMismatch,
        isTrue,
      );
      expect(
        validateTeamInMatch(matches: matchesWithOld, teamNumber: '9999Z', matchId: 'Q 1').isMismatch,
        isFalse,
      );
      expect(
        validateTeamInMatch(
          matches: matchesWithOld,
          teamNumber: '2056A',
          matchId: 'Q 1 (Old schedule)',
        ).isMismatch,
        isFalse,
      );
      expect(
        validateTeamInMatch(
          matches: matchesWithOld,
          teamNumber: '9999Z',
          matchId: 'Qualification 1 (Old schedule)',
        ).isMismatch,
        isTrue,
      );
    });

    test('supports multi-division matches sharing the same match name', () {
      final multiDiv = [
        buildMatch(matchId: 'd1_q1', divisionId: 1, name: 'Qualification 1', red: ['11A', '21A'], blue: ['31A', '41A']),
        buildMatch(matchId: 'd2_q1', divisionId: 2, name: 'Qualification 1', red: ['51B', '61B'], blue: ['71B', '81B']),
      ];

      expect(
        validateTeamInMatch(matches: multiDiv, teamNumber: '61B', matchId: 'Q 1').isMismatch,
        isFalse,
      );

      final mismatch = validateTeamInMatch(matches: multiDiv, teamNumber: '9999Z', matchId: 'Q 1');
      expect(mismatch.isMismatch, isTrue);
      expect(mismatch.matchedMatches.length, 2);
      expect(mismatch.assignedTeams, ['11A', '21A', '31A', '41A', '51B', '61B', '71B', '81B']);
    });

    test('returns no mismatch for empty inputs, empty schedule, unknown matches, or unassigned teams', () {
      expect(validateTeamInMatch(matches: sampleMatches, teamNumber: '9999Z', matchId: null).isMismatch, isFalse);
      expect(validateTeamInMatch(matches: sampleMatches, teamNumber: '9999Z', matchId: '   ').isMismatch, isFalse);
      expect(validateTeamInMatch(matches: sampleMatches, teamNumber: '', matchId: 'Q 12').isMismatch, isFalse);
      expect(validateTeamInMatch(matches: const [], teamNumber: '9999Z', matchId: 'Q 12').isMismatch, isFalse);
      expect(validateTeamInMatch(matches: sampleMatches, teamNumber: '9999Z', matchId: 'Skills 1').isMismatch, isFalse);

      final unassigned = [
        buildMatch(matchId: 'm_empty', name: 'Finals 1-2'),
      ];
      expect(validateTeamInMatch(matches: unassigned, teamNumber: '9999Z', matchId: 'F 1-2').isMismatch, isFalse);
    });
  });

  group('matchNamesEquivalent', () {
    test('matches equivalent formats across qualification, practice, finals, QF, and RR', () {
      const qualVariants = ['Q12', 'Q 12', 'Qualification 12', 'Qual #12', 'Teamwork 12', '12'];
      for (final a in qualVariants) {
        for (final b in qualVariants) {
          expect(matchNamesEquivalent(a, b), isTrue, reason: '$a should match $b');
        }
      }

      const practiceVariants = ['P2', 'P 2', 'Practice 2'];
      for (final a in practiceVariants) {
        for (final b in practiceVariants) {
          expect(matchNamesEquivalent(a, b), isTrue, reason: '$a should match $b');
        }
      }

      const finalsVariants = ['F1-1', 'F 1-1', 'Finals 1-1'];
      for (final a in finalsVariants) {
        for (final b in finalsVariants) {
          expect(matchNamesEquivalent(a, b), isTrue, reason: '$a should match $b');
        }
      }

      expect(matchNamesEquivalent('QF1-2', 'QF 1-2'), isTrue);
      expect(matchNamesEquivalent('RR 1-1', 'RR1-1'), isTrue);
    });

    test('returns false for different matches and null/empty/whitespace inputs', () {
      expect(matchNamesEquivalent('Q 1', 'Q 12'), isFalse);
      expect(matchNamesEquivalent('P 1', 'Q 1'), isFalse);
      expect(matchNamesEquivalent('F 1-1', 'F 1-2'), isFalse);
      expect(matchNamesEquivalent(null, 'Q 1'), isFalse);
      expect(matchNamesEquivalent('Q 1', null), isFalse);
      expect(matchNamesEquivalent('', 'Q 1'), isFalse);
      expect(matchNamesEquivalent('   ', '   '), isFalse);
      expect(matchNamesEquivalent(null, null), isFalse);
    });

    test('enforces old-schedule parity', () {
      expect(
        matchNamesEquivalent('Q 12 (Old schedule)', 'Qualification 12 (Old schedule)'),
        isTrue,
      );
      expect(
        matchNamesEquivalent('Q 12 (Old schedule)', 'Q 12'),
        isFalse,
      );
      expect(
        matchNamesEquivalent('Q 12', 'Qualification 12 (Old schedule)'),
        isFalse,
      );
    });
  });
}
