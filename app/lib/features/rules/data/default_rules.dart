// Generated Game Rules with summaries from official Game Manual Quick Reference Guides
import 'dart:ui';
import '../models/rule_model.dart';

const List<RuleModel> _v5rc20262027Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg1'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg2'),
  RuleModel(code: '<SG3>', title: 'Vertical expansion is limited', description: 'Vertical expansion is limited', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg3'),
  RuleModel(code: '<SG4>', title: 'Keep Scoring Objects in the Field', description: 'Keep Scoring Objects in the Field', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg4'),
  RuleModel(code: '<SG5>', title: 'Each Robot gets one Pin as a Preload', description: 'Each Robot gets one Pin as a Preload', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg5'),
  RuleModel(code: '<SG6>', title: 'Possession is limited to a maximum of one Pin and one Cup', description: 'Possession is limited to a maximum of one Pin and one Cup', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg6'),
  RuleModel(code: '<SG7>', title: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', description: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg7'),
  RuleModel(code: '<SG8>', title: 'Engage with the Midfield and Autonomous Line during the Autonomous Period at your own risk', description: 'Engage with the Midfield and Autonomous Line during the Autonomous Period at your own risk', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg8'),
  RuleModel(code: '<SG9>', title: 'Alliance Goals are protected', description: 'Alliance Goals are protected', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg9'),
  RuleModel(code: '<SG10>', title: 'Scoring Objects can\'t be removed from neutral or opponent-Alliance Goals', description: 'Scoring Objects can\'t be removed from neutral or opponent-Alliance Goals', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg10'),
  RuleModel(code: '<SG11>', title: 'Match Loads may be introduced during the Match under certain conditions', description: 'Match Loads may be introduced during the Match under certain conditions', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg11'),
  RuleModel(code: '<SG12>', title: 'Some rules change during the Endgame period', description: 'Some rules change during the Endgame period', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg12'),
  RuleModel(code: '<SG13>', title: 'Load Zones are protected', description: 'Load Zones are protected', group: 'Specific Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sg13'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All scoring statuses are evaluated after the Match ends', description: 'All scoring statuses are evaluated after the Match ends', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc1'),
  RuleModel(code: '<SC2>', title: 'Placed Scoring Object criteria', description: 'Placed Scoring Object criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc2'),
  RuleModel(code: '<SC3>', title: 'Each Placed Pin can have zero, one, or two Scored halves', description: 'Each Placed Pin can have zero, one, or two Scored halves', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc3'),
  RuleModel(code: '<SC4>', title: 'A Toggle is considered set to a color when it meets all of the following criteria', description: 'A Toggle is considered set to a color when it meets all of the following criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc4'),
  RuleModel(code: '<SC5>', title: 'Yellow Pin Ownership', description: 'Yellow Pin Ownership', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc5'),
  RuleModel(code: '<SC6>', title: 'Robot Midfield criteria', description: 'Robot Midfield criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc6'),
  RuleModel(code: '<SC7>', title: 'Autonomous Bonus criteria', description: 'Autonomous Bonus criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc7'),
  RuleModel(code: '<SC8>', title: 'Autonomous Win Point criteria', description: 'Autonomous Win Point criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#sc8'),
  // General Game Rules
  RuleModel(code: '<GG1>', title: 'Only Drive Team Members, and only in the Alliance Station', description: 'Only Drive Team Members, and only in the Alliance Station', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg1'),
  RuleModel(code: '<GG2>', title: 'A Team\'s Robot should attend every Match', description: 'A Team\'s Robot should attend every Match', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg2'),
  RuleModel(code: '<GG3>', title: 'Robots on the Field must be ready to play', description: 'Robots on the Field must be ready to play', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg3'),
  RuleModel(code: '<GG4>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg4'),
  RuleModel(code: '<GG5>', title: 'Match replays are allowed, but rare', description: 'Match replays are allowed, but rare', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg5'),
  RuleModel(code: '<GG6>', title: 'Disqualifications', description: 'Disqualifications', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg6'),
  RuleModel(code: '<GG7>', title: 'Time-outs', description: 'Time-outs', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg7'),
  RuleModel(code: '<GG8>', title: 'Keep your Robots together', description: 'Keep your Robots together', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg8'),
  RuleModel(code: '<GG9>', title: 'Don\'t hook your Robot to the Field, and don\'t get Entangled', description: 'Don\'t hook your Robot to the Field, and don\'t get Entangled', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg9'),
  RuleModel(code: '<GG10>', title: 'The red Alliance may choose to place last', description: 'The red Alliance may choose to place last', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg10'),
  RuleModel(code: '<GG11>', title: 'Controllers must stay connected to the Field', description: 'Controllers must stay connected to the Field', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg11'),
  RuleModel(code: '<GG12>', title: 'Autonomous means "no humans"', description: 'Autonomous means "no humans"', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg12'),
  RuleModel(code: '<GG13>', title: 'All rules still apply in the Autonomous Period', description: 'All rules still apply in the Autonomous Period', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg13'),
  RuleModel(code: '<GG14>', title: 'Don\'t destroy other Robots. But, be prepared to encounter defense', description: 'Don\'t destroy other Robots. But, be prepared to encounter defense', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg14'),
  RuleModel(code: '<GG15>', title: 'Offensive Robots get the "benefit of the doubt" when judgment calls are required', description: 'Offensive Robots get the "benefit of the doubt" when judgment calls are required', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg15'),
  RuleModel(code: '<GG16>', title: 'You can\'t force an opponent into a penalty', description: 'You can\'t force an opponent into a penalty', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg16'),
  RuleModel(code: '<GG17>', title: 'No Holding for more than a 3-count', description: 'No Holding for more than a 3-count', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg17'),
  RuleModel(code: '<GG18>', title: 'Use Scoring Objects to play the game', description: 'Use Scoring Objects to play the game', group: 'General Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#gg18'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#g1'),
  RuleModel(code: '<G2>', title: 'V5RC is a Student-centered program', description: 'V5RC is a Student-centered program', group: 'General Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#g2'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#g3'),
  RuleModel(code: '<G4>', title: 'All work must represent the skill level of the Students on the Team', description: 'All work must represent the skill level of the Students on the Team', group: 'General Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#g4'),
  RuleModel(code: '<G5>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'General Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#g5'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Be safe out there', description: 'Be safe out there', group: 'Safety Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#s1'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#s2'),
  RuleModel(code: '<S3>', title: 'Each Student Team member must have a completed participant release form on file', description: 'Each Student Team member must have a completed participant release form on file', group: 'Safety Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#s3'),
  RuleModel(code: '<S4>', title: 'Stay inside the Field', description: 'Stay inside the Field', group: 'Safety Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#s4'),
  RuleModel(code: '<S5>', title: 'Wear safety glasses', description: 'Wear safety glasses', group: 'Safety Rules', link: 'https://manuals.vex.com/v5/override/v2.2/game/#s5'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r1'),
  RuleModel(code: '<R2>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r2'),
  RuleModel(code: '<R3>', title: 'Robots must fit within an 18" x 18" x 18" volume', description: 'Robots must fit within an 18" x 18" x 18" volume', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r3'),
  RuleModel(code: '<R4>', title: 'Officially registered Team numbers must be displayed on Robot License Plates', description: 'Officially registered Team numbers must be displayed on Robot License Plates', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r4'),
  RuleModel(code: '<R5>', title: 'Let go of Scoring Objects after the Match', description: 'Let go of Scoring Objects after the Match', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r5'),
  RuleModel(code: '<R6>', title: 'Robots have one Brain', description: 'Robots have one Brain', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r6'),
  RuleModel(code: '<R7>', title: 'Keep the power button or battery connection accessible', description: 'Keep the power button or battery connection accessible', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r7'),
  RuleModel(code: '<R8>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r8'),
  RuleModel(code: '<R9>', title: 'Use a "Competition Template" for programming', description: 'Use a "Competition Template" for programming', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r9'),
  RuleModel(code: '<R10>', title: 'Motors are limited', description: 'Motors are limited', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r10'),
  RuleModel(code: '<R11>', title: 'Subsystems 1 & 2 have a combined motor limit', description: 'Subsystems 1 & 2 have a combined motor limit', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r11'),
  RuleModel(code: '<R12>', title: 'Electrical power comes from VEX batteries only', description: 'Electrical power comes from VEX batteries only', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r12'),
  RuleModel(code: '<R13>', title: 'Robots use VEXnet', description: 'Robots use VEXnet', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r13'),
  RuleModel(code: '<R14>', title: 'Give the radio some space', description: 'Give the radio some space', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r14'),
  RuleModel(code: '<R15>', title: 'One or two Controllers per Robot', description: 'One or two Controllers per Robot', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r15'),
  RuleModel(code: '<R16>', title: 'Robots are built from the VEX V5 system', description: 'Robots are built from the VEX V5 system', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r16'),
  RuleModel(code: '<R17>', title: 'New VEX parts are legal', description: 'New VEX parts are legal', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r17'),
  RuleModel(code: '<R18>', title: 'Prohibited Items', description: 'Prohibited Items', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r18'),
  RuleModel(code: '<R19>', title: 'Certain non-VEX components are allowed', description: 'Certain non-VEX components are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r19'),
  RuleModel(code: '<R20>', title: 'Custom V5 Smart Cables are allowed', description: 'Custom V5 Smart Cables are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r20'),
  RuleModel(code: '<R21>', title: 'A limited amount of tape is allowed', description: 'A limited amount of tape is allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r21'),
  RuleModel(code: '<R22>', title: 'Certain non-VEX fasteners are allowed', description: 'Certain non-VEX fasteners are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r22'),
  RuleModel(code: '<R23>', title: 'Visual decorations are allowed', description: 'Visual decorations are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r23'),
  RuleModel(code: '<R24>', title: 'A limited amount of custom plastic is allowed', description: 'A limited amount of custom plastic is allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r24'),
  RuleModel(code: '<R25>', title: 'Pneumatics are limited', description: 'Pneumatics are limited', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r25'),
  RuleModel(code: '<R26>', title: 'The VEX Pressure Gauge is a required part if a Robot includes pneumatics', description: 'The VEX Pressure Gauge is a required part if a Robot includes pneumatics', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r26'),
  RuleModel(code: '<R27>', title: 'Most modifications to non-electrical components are allowed', description: 'Most modifications to non-electrical components are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r27'),
  RuleModel(code: '<R28>', title: 'No modifications to electronic or pneumatic components are allowed', description: 'No modifications to electronic or pneumatic components are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/robot/#r28'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/skills/#rsc1'),
  RuleModel(code: '<RSC2>', title: 'Match play is different in Robot Skills Matches', description: 'Match play is different in Robot Skills Matches', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/skills/#rsc2'),
  RuleModel(code: '<RSC3>', title: 'Scoring Robot Skills Matches', description: 'Scoring Robot Skills Matches', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/skills/#rsc3'),
  RuleModel(code: '<RSC4>', title: 'Field setup for Robot Skills Matches', description: 'Field setup for Robot Skills Matches', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/skills/#rsc4'),
  RuleModel(code: '<RSC5>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/skills/#rsc5'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'Head Referees have ultimate and final authority on all gameplay and Robot ruling decisions', description: 'Head Referees have ultimate and final authority on all gameplay and Robot ruling decisions', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t1'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t2'),
  RuleModel(code: '<T3>', title: 'Drive Team Members are permitted to immediately appeal a Head Referee\'s ruling', description: 'Drive Team Members are permitted to immediately appeal a Head Referee\'s ruling', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t3'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t4'),
  RuleModel(code: '<T5>', title: 'Be prepared for minor Field variance', description: 'Be prepared for minor Field variance', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t5'),
  RuleModel(code: '<T6>', title: 'Fields may be repaired at the Event Partner\'s discretion', description: 'Fields may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t6'),
  RuleModel(code: '<T7>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t7'),
  RuleModel(code: '<T8>', title: 'There are three types of Field control that may be used', description: 'There are three types of Field control that may be used', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t8'),
  RuleModel(code: '<T9>', title: 'There are two types of Field Perimeter that may be used', description: 'There are two types of Field Perimeter that may be used', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t9'),
  RuleModel(code: '<T10>', title: 'Qualification Matches follow the Match Schedule', description: 'Qualification Matches follow the Match Schedule', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t10'),
  RuleModel(code: '<T11>', title: 'Each Team will have at least six Qualification Matches', description: 'Each Team will have at least six Qualification Matches', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t11'),
  RuleModel(code: '<T12>', title: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', description: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t12'),
  RuleModel(code: '<T13>', title: 'Qualification Matches tiebreakers', description: 'Qualification Matches tiebreakers', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t13'),
  RuleModel(code: '<T14>', title: 'Small Tournaments have fewer Alliances', description: 'Small Tournaments have fewer Alliances', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t14'),
  RuleModel(code: '<T15>', title: 'Send a Student representative to Alliance Selection', description: 'Send a Student representative to Alliance Selection', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t15'),
  RuleModel(code: '<T16>', title: 'Each Team may only be invited once to join one Alliance', description: 'Each Team may only be invited once to join one Alliance', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t16'),
  RuleModel(code: '<T17>', title: 'Elimination Matches follow the Elimination Bracket', description: 'Elimination Matches follow the Elimination Bracket', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t17'),
  RuleModel(code: '<T18>', title: 'Elimination Matches are a blend of "Best of 1" and "Best of 3"', description: 'Elimination Matches are a blend of "Best of 1" and "Best of 3"', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t18'),
  RuleModel(code: '<T19>', title: 'Ties in Elimination Matches lead to limited rematches', description: 'Ties in Elimination Matches lead to limited rematches', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t19'),
  RuleModel(code: '<T20>', title: 'Skills Match Schedule', description: 'Skills Match Schedule', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t20'),
  RuleModel(code: '<T21>', title: 'Skills Challenge Fields do not require the same modifications as the Head-to-Head Fields', description: 'Skills Challenge Fields do not require the same modifications as the Head-to-Head Fields', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t21'),
  RuleModel(code: '<T22>', title: 'Skills Rankings at events', description: 'Skills Rankings at events', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t22'),
  RuleModel(code: '<T23>', title: 'Skills Rankings globally', description: 'Skills Rankings globally', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t23'),
  RuleModel(code: '<T24>', title: 'Robot Skills at League Events', description: 'Robot Skills at League Events', group: 'Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/event/#t24'),
  // VEX U Game Rules
  RuleModel(code: '<VUG1>', title: 'Different Robot starting sizes', description: 'Different Robot starting sizes', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug1'),
  RuleModel(code: '<VUG2>', title: 'Different Robot placement than rule <GG10>', description: 'Different Robot placement than rule <GG10>', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug2'),
  RuleModel(code: '<VUG3>', title: 'Some electronic devices may be in motion or moving at the beginning of the Match', description: 'Some electronic devices may be in motion or moving at the beginning of the Match', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug3'),
  RuleModel(code: '<VUG4>', title: 'Different availability of Loaders', description: 'Different availability of Loaders', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug4'),
  RuleModel(code: '<VUG5>', title: 'Different scoring during the Autonomous Period', description: 'Different scoring during the Autonomous Period', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug5'),
  RuleModel(code: '<VUG6>', title: 'Different Autonomous Win Point criteria', description: 'Different Autonomous Win Point criteria', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug6'),
  RuleModel(code: '<VUG7>', title: 'Different expansion in the Midfield during the Endgame period', description: 'Different expansion in the Midfield during the Endgame period', group: 'VEX U Game Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vug7'),
  // VEX U Robot Rules
  RuleModel(code: '<VUR1>', title: 'Teams may use two (2) Robots in each Match', description: 'Teams may use two (2) Robots in each Match', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur1'),
  RuleModel(code: '<VUR2>', title: 'Teams may use any official VEX Robotics products, other than the exceptions listed below', description: 'Teams may use any official VEX Robotics products, other than the exceptions listed below', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur2'),
  RuleModel(code: '<VUR3>', title: 'Fabricated Parts may be made by applying the following processes to Raw Stock', description: 'Fabricated Parts may be made by applying the following processes to Raw Stock', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur3'),
  RuleModel(code: '<VUR4>', title: 'Fabricated Parts must be made from legal Raw Stock', description: 'Fabricated Parts must be made from legal Raw Stock', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur4'),
  RuleModel(code: '<VUR5>', title: 'The following material types are not considered Raw Stock', description: 'The following material types are not considered Raw Stock', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur5'),
  RuleModel(code: '<VUR6>', title: 'Fabricated Parts cannot be made from Raw Stock which poses a safety or damage risk', description: 'Fabricated Parts cannot be made from Raw Stock which poses a safety or damage risk', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur6'),
  RuleModel(code: '<VUR7>', title: 'Fabricated Parts must be made by Team members', description: 'Fabricated Parts must be made by Team members', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur7'),
  RuleModel(code: '<VUR8>', title: 'Teams may use commercially-available springs on their Robots', description: 'Teams may use commercially-available springs on their Robots', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur8'),
  RuleModel(code: '<VUR9>', title: 'Teams may use commercially available fastener hardware on their Robot', description: 'Teams may use commercially available fastener hardware on their Robot', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur9'),
  RuleModel(code: '<VUR10>', title: 'Each Robot must utilize exactly one (1) V5 Robot Brain and at least one (1) V5 Robot Radio', description: 'Each Robot must utilize exactly one (1) V5 Robot Brain and at least one (1) V5 Robot Radio', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur10'),
  RuleModel(code: '<VUR11>', title: 'There is no restriction on the number of V5 Smart Motors', description: 'There is no restriction on the number of V5 Smart Motors', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur11'),
  RuleModel(code: '<VUR12>', title: 'There is no restriction on Sensors, External Processors, or Additional Electronics', description: 'There is no restriction on Sensors, External Processors, or Additional Electronics', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur12'),
  RuleModel(code: '<VUR13>', title: 'Commercially available Electromechanical Assemblies are not legal', description: 'Commercially available Electromechanical Assemblies are not legal', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur13'),
  RuleModel(code: '<VUR14>', title: 'Teams may utilize an unlimited amount of the following pneumatic components', description: 'Teams may utilize an unlimited amount of the following pneumatic components', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur14'),
  RuleModel(code: '<VUR15>', title: 'Teams may use commercially available bearings on their Robot', description: 'Teams may use commercially available bearings on their Robot', group: 'VEX U Robot Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vur15'),
  // VEX U Robot Skills Challenge Rules
  RuleModel(code: '<VURS1>', title: 'VEX U Robot Skills Matches are set up differently than V5RC Robot Skills Matches', description: 'VEX U Robot Skills Matches are set up differently than V5RC Robot Skills Matches', group: 'VEX U Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vurs1'),
  RuleModel(code: '<VURS2>', title: 'Teams are permitted to use both Robots in their VEX U Robot Skills Matches', description: 'Teams are permitted to use both Robots in their VEX U Robot Skills Matches', group: 'VEX U Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vurs2'),
  RuleModel(code: '<VURS3>', title: 'Both Robots must start the Robot Skills Match in legal starting positions for the red Alliance', description: 'Both Robots must start the Robot Skills Match in legal starting positions for the red Alliance', group: 'VEX U Robot Skills Challenge Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vurs3'),
  // VEX U Tournament Rules
  RuleModel(code: '<VUT1>', title: 'VURC Head-to-Head Matches will be played 1-Team vs. 1-Team', description: 'VURC Head-to-Head Matches will be played 1-Team vs. 1-Team', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut1'),
  RuleModel(code: '<VUT2>', title: 'Qualification Matches will be conducted in the same manner as in a V5RC Tournament', description: 'Qualification Matches will be conducted in the same manner as in a V5RC Tournament', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut2'),
  RuleModel(code: '<VUT3>', title: 'Elimination Matches will be conducted in the same manner, but without an Alliance Selection', description: 'Elimination Matches will be conducted in the same manner, but without an Alliance Selection', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut3'),
  RuleModel(code: '<VUT4>', title: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds', description: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut4'),
  RuleModel(code: '<VUT5>', title: 'The Driver Controlled Period is shortened to 90 seconds', description: 'The Driver Controlled Period is shortened to 90 seconds', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut5'),
  RuleModel(code: '<VUT6>', title: 'VURC Tournaments have fewer Teams in Elimination Matches', description: 'VURC Tournaments have fewer Teams in Elimination Matches', group: 'VEX U Tournament Rules', link: 'https://manuals.vex.com/v5/override/v2.2/vex-u/#vut6'),
];

const _v5rc20262027Ruleset = GameRuleset(
  gameTitle: 'Override',
  season: '2026-2027',
  program: 'V5RC',
  version: 'Version 2.2',
  manualUrl: 'https://manuals.vex.com/v5/override/v2.2/game/',
  qaUrl: 'https://events.vex.com/V5RC/2026-2027/QA',
  rules: _v5rc20262027Rules,
);

const List<RuleModel> _v5rc20252026Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Vertical expansion is limited', description: 'Vertical expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Keep Blocks in the Field', description: 'Keep Blocks in the Field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG5>', title: 'Each Robot gets one Block as a Preload', description: 'Each Robot gets one Block as a Preload', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6>', title: 'A Robot may carry, push, or plow an unlimited number of Blocks', description: 'A Robot may carry, push, or plow an unlimited number of Blocks', group: 'Specific Game Rules'),
  RuleModel(code: '<SG7>', title: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', description: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', group: 'Specific Game Rules'),
  RuleModel(code: '<SG8>', title: 'Engage with the Autonomous Line at your own risk', description: 'Engage with the Autonomous Line at your own risk', group: 'Specific Game Rules'),
  RuleModel(code: '<SG9>', title: 'Match Loads may be introduced during the Match under certain conditions', description: 'Match Loads may be introduced during the Match under certain conditions', group: 'Specific Game Rules'),
  RuleModel(code: '<SG10>', title: 'Don\'t reach inside enclosed sections of Goals, and no Goalkeeping', description: 'Don\'t reach inside enclosed sections of Goals, and no Goalkeeping', group: 'Specific Game Rules'),
  RuleModel(code: '<SG11>', title: 'Park Zones are protected during the endgame', description: 'Park Zones are protected during the endgame', group: 'Specific Game Rules'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All Scoring statuses are evaluated after the Match ends', description: 'All Scoring statuses are evaluated after the Match ends', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'Scored Block criteria', description: 'Scored Block criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'Controlled criteria', description: 'Controlled criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'Parked Robot criteria', description: 'Parked Robot criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'Scoring of the Autonomous Bonus is immediately after the Autonomous Period ends', description: 'Scoring of the Autonomous Bonus is immediately after the Autonomous Period ends', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'Autonomous Win Point', description: 'Autonomous Win Point', group: 'Scoring Rules'),
  // General Game Rules
  RuleModel(code: '<GG1>', title: 'Only Drive Team Members, and only in the Alliance Station', description: 'Only Drive Team Members, and only in the Alliance Station', group: 'General Game Rules'),
  RuleModel(code: '<GG2>', title: 'A Team\'s Robot should attend every Match', description: 'A Team\'s Robot should attend every Match', group: 'General Game Rules'),
  RuleModel(code: '<GG3>', title: 'Robots on the Field must be ready to play', description: 'Robots on the Field must be ready to play', group: 'General Game Rules'),
  RuleModel(code: '<GG4>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Game Rules'),
  RuleModel(code: '<GG5>', title: 'Match replays are allowed, but rare', description: 'Match replays are allowed, but rare', group: 'General Game Rules'),
  RuleModel(code: '<GG6>', title: 'Disqualifications', description: 'Disqualifications', group: 'General Game Rules'),
  RuleModel(code: '<GG7>', title: 'Time Outs', description: 'Time Outs', group: 'General Game Rules'),
  RuleModel(code: '<GG8>', title: 'Keep your Robot together', description: 'Keep your Robot together', group: 'General Game Rules'),
  RuleModel(code: '<GG9>', title: 'Don\'t hook your Robot to the Field, and don\'t get Entangled', description: 'Don\'t hook your Robot to the Field, and don\'t get Entangled', group: 'General Game Rules'),
  RuleModel(code: '<GG10>', title: 'The red Alliance places last', description: 'The red Alliance places last', group: 'General Game Rules'),
  RuleModel(code: '<GG11>', title: 'Controllers must stay connected to the Field', description: 'Controllers must stay connected to the Field', group: 'General Game Rules'),
  RuleModel(code: '<GG12>', title: 'Autonomous means "no humans"', description: 'Autonomous means "no humans"', group: 'General Game Rules'),
  RuleModel(code: '<GG13>', title: 'All rules still apply in the Autonomous Period', description: 'All rules still apply in the Autonomous Period', group: 'General Game Rules'),
  RuleModel(code: '<GG14>', title: 'Don\'t destroy other Robots', description: 'Don\'t destroy other Robots', group: 'General Game Rules'),
  RuleModel(code: '<GG15>', title: 'Offensive Robots get the "benefit of the doubt" when judgment calls are required', description: 'Offensive Robots get the "benefit of the doubt" when judgment calls are required', group: 'General Game Rules'),
  RuleModel(code: '<GG16>', title: 'You can\'t force an opponent into a penalty', description: 'You can\'t force an opponent into a penalty', group: 'General Game Rules'),
  RuleModel(code: '<GG17>', title: 'No Holding for more than a 3-count', description: 'No Holding for more than a 3-count', group: 'General Game Rules'),
  RuleModel(code: '<GG18>', title: 'Use Blocks to play the game', description: 'Use Blocks to play the game', group: 'General Game Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'V5RC is a Student-centered program', description: 'V5RC is a Student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'All work must represent the skill level of the Students on the Team', description: 'All work must represent the skill level of the Students on the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Each Student can only belong to one Team', description: 'Each Student can only belong to one Team', group: 'General Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Be safe out there', description: 'Be safe out there', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  RuleModel(code: '<S3>', title: 'Stay inside the Field', description: 'Stay inside the Field', group: 'Safety Rules'),
  RuleModel(code: '<S4>', title: 'Drive Team Members must wear eye protection', description: 'Drive Team Members must wear eye protection', group: 'Safety Rules'),
  RuleModel(code: '<S5>', title: 'Each Student Team member must have a completed participant release form on file', description: 'Each Student Team member must have a completed participant release form on file', group: 'Safety Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team\'s skill level', description: 'Robots must represent the Team\'s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Robots must fit within an 18" x 18" x 18" volume', description: 'Robots must fit within an 18" x 18" x 18" volume', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'Officially registered Team numbers must be displayed on Robot license plates', description: 'Officially registered Team numbers must be displayed on Robot license plates', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Let go of Blocks after the Match', description: 'Let go of Blocks after the Match', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Robots have one Brain', description: 'Robots have one Brain', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Keep the power button accessible', description: 'Keep the power button accessible', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Use a "Competition Template" for programming', description: 'Use a "Competition Template" for programming', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Motors are limited', description: 'Motors are limited', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'Electrical power comes from VEX batteries only', description: 'Electrical power comes from VEX batteries only', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'Robots use VEXnet', description: 'Robots use VEXnet', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'Give the radio some space', description: 'Give the radio some space', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'One or two Controllers per Robot', description: 'One or two Controllers per Robot', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'Robots are built from the VEX V5 system', description: 'Robots are built from the VEX V5 system', group: 'Robot Rules'),
  RuleModel(code: '<R18>', title: 'New VEX parts are legal', description: 'New VEX parts are legal', group: 'Robot Rules'),
  RuleModel(code: '<R19>', title: 'Prohibited Items', description: 'Prohibited Items', group: 'Robot Rules'),
  RuleModel(code: '<R20>', title: 'Certain non-VEX components are allowed', description: 'Certain non-VEX components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R21>', title: 'Custom V5 Smart Cables are allowed', description: 'Custom V5 Smart Cables are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R22>', title: 'A limited amount of tape is allowed', description: 'A limited amount of tape is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R23>', title: 'Certain non-VEX fasteners are allowed', description: 'Certain non-VEX fasteners are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R24>', title: 'Visual decorations are allowed', description: 'Visual decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R25>', title: 'A limited amount of custom plastic is allowed', description: 'A limited amount of custom plastic is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R26>', title: 'Pneumatics are limited', description: 'Pneumatics are limited', group: 'Robot Rules'),
  RuleModel(code: '<R27>', title: 'Most modifications to non-electrical components are allowed', description: 'Most modifications to non-electrical components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R28>', title: 'No modifications to electronic or pneumatic components are allowed', description: 'No modifications to electronic or pneumatic components are allowed', group: 'Robot Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Scoring Robot Skills Matches', description: 'Scoring Robot Skills Matches', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Robot and Field setup for Robot Skills Matches', description: 'Robot and Field setup for Robot Skills Matches', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'Head Referees have final authority on all gameplay and Robot ruling decisions', description: 'Head Referees have final authority on all gameplay and Robot ruling decisions', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'Drive Team Members are permitted to immediately appeal a Head Referee\'s ruling', description: 'Drive Team Members are permitted to immediately appeal a Head Referee\'s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'Be prepared for minor Field variance', description: 'Be prepared for minor Field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Fields may be repaired at the Event Partner\'s discretion', description: 'Fields may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'There are three types of field control that may be used', description: 'There are three types of field control that may be used', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'There are two types of Field Perimeter that may be used', description: 'There are two types of Field Perimeter that may be used', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Qualification Matches follow the Match Schedule', description: 'Qualification Matches follow the Match Schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Each Team will have at least six Qualification Matches', description: 'Each Team will have at least six Qualification Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', description: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Qualification Match tiebreakers', description: 'Qualification Match tiebreakers', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Small tournaments have fewer Alliances', description: 'Small tournaments have fewer Alliances', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Send a Student representative to Alliance Selection', description: 'Send a Student representative to Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'Each Team may only be invited once to join one Alliance', description: 'Each Team may only be invited once to join one Alliance', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Elimination Matches follow the Elimination Bracket', description: 'Elimination Matches follow the Elimination Bracket', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Elimination Matches are a blend of "Best of 1" and "Best of 3"', description: 'Elimination Matches are a blend of "Best of 1" and "Best of 3"', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Ties in Elimination Matches lead to limited rematches', description: 'Ties in Elimination Matches lead to limited rematches', group: 'Tournament Rules'),
  RuleModel(code: '<T20>', title: 'Skills Match Schedule', description: 'Skills Match Schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T21>', title: 'Skills Challenge Fields do not require the same modifications as the Head-to-Head Fields', description: 'Skills Challenge Fields do not require the same modifications as the Head-to-Head Fields', group: 'Tournament Rules'),
  RuleModel(code: '<T22>', title: 'Skills rankings at events', description: 'Skills rankings at events', group: 'Tournament Rules'),
  RuleModel(code: '<T23>', title: 'Skills rankings globally', description: 'Skills rankings globally', group: 'Tournament Rules'),
  RuleModel(code: '<T24>', title: 'Robot Skills at league events', description: 'Robot Skills at league events', group: 'Tournament Rules'),
  // VEX U Game Rules
  RuleModel(code: '<VUG1>', title: 'Different Robot placement than rule <GG10>', description: 'Different Robot placement than rule <GG10>', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG2>', title: 'Different expansion', description: 'Different expansion', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG3>', title: 'Different availability of Loaders', description: 'Different availability of Loaders', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG4>', title: 'Different Autonomous Win Point criteria', description: 'Different Autonomous Win Point criteria', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG5>', title: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', description: 'Don\'t cross the Autonomous Line, and don\'t interfere with your opponents\' actions', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG6>', title: 'Engage with the Autonomous Line and Neutral Zone at your own risk', description: 'Engage with the Autonomous Line and Neutral Zone at your own risk', group: 'VEX U Game Rules'),
  RuleModel(code: '<VUG7>', title: 'Some electronic devices may be in motion or moving at the beginning of the Match', description: 'Some electronic devices may be in motion or moving at the beginning of the Match', group: 'VEX U Game Rules'),
  // VEX U Robot Rules
  RuleModel(code: '<VUR1>', title: 'Teams may use two (2) Robots', description: 'Teams may use two (2) Robots', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR2>', title: 'Teams may use any official VEX Robotics products, other than the listed exceptions', description: 'Teams may use any official VEX Robotics products, other than the listed exceptions', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR3>', title: 'Fabricated Parts', description: 'Fabricated Parts', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR4>', title: 'Raw Stock', description: 'Raw Stock', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR5>', title: 'The following material types are not considered Raw Stock', description: 'The following material types are not considered Raw Stock', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR6>', title: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk', description: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR7>', title: 'Fabricated Parts must be made by Team members', description: 'Fabricated Parts must be made by Team members', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR8>', title: 'Springs', description: 'Springs', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR9>', title: 'Fasteners', description: 'Fasteners', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR10>', title: 'One (1) V5 Robot Brain and up to two (2) V5 Robot Radios', description: 'One (1) V5 Robot Brain and up to two (2) V5 Robot Radios', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR11>', title: 'No motor restrictions', description: 'No motor restrictions', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR12>', title: 'No Sensor and other Additional Electronics restrictions', description: 'No Sensor and other Additional Electronics restrictions', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR13>', title: 'Commercially available Electromechanical Assemblies are not legal', description: 'Commercially available Electromechanical Assemblies are not legal', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR14>', title: 'Unlimited amount of the following commercially available pneumatic components', description: 'Unlimited amount of the following commercially available pneumatic components', group: 'VEX U Robot Rules'),
  RuleModel(code: '<VUR15>', title: 'Teams may use commercially available bearings on their Robot', description: 'Teams may use commercially available bearings on their Robot', group: 'VEX U Robot Rules'),
  // VEX U Robot Skills Challenge Rules
  RuleModel(code: '<VURS1>', title: 'VURC Robot Skills Matches use the same Field layout as VURC Head-to-Head Matches', description: 'VURC Robot Skills Matches use the same Field layout as VURC Head-to-Head Matches', group: 'VEX U Robot Skills Challenge Rules'),
  RuleModel(code: '<VURS2>', title: 'Both Robots must start the Robot Skills Match in starting positions for the red Alliance', description: 'Both Robots must start the Robot Skills Match in starting positions for the red Alliance', group: 'VEX U Robot Skills Challenge Rules'),
  RuleModel(code: '<VURS3>', title: 'Teams are permitted to use both Robots in VEX U Robot Skills Matches', description: 'Teams are permitted to use both Robots in VEX U Robot Skills Matches', group: 'VEX U Robot Skills Challenge Rules'),
  // VEX U Tournament Rules
  RuleModel(code: '<VUT1>', title: 'VURC Matches are played 1-Team vs. 1-Team', description: 'VURC Matches are played 1-Team vs. 1-Team', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT2>', title: 'Qualification Matches are conducted in a revised 1v1 format', description: 'Qualification Matches are conducted in a revised 1v1 format', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT3>', title: 'Elimination Matches will be conducted without an Alliance Selection', description: 'Elimination Matches will be conducted without an Alliance Selection', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT4>', title: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds', description: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT5>', title: 'The Driver Controlled Period is shortened to 90 seconds', description: 'The Driver Controlled Period is shortened to 90 seconds', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT6>', title: 'VEX U Student eligibility', description: 'VEX U Student eligibility', group: 'VEX U Tournament Rules'),
  RuleModel(code: '<VUT7>', title: 'VURC tournaments have fewer Teams in Eliminations', description: 'VURC tournaments have fewer Teams in Eliminations', group: 'VEX U Tournament Rules'),
];

const _v5rc20252026Ruleset = GameRuleset(
  gameTitle: 'Push Back',
  season: '2025-2026',
  program: 'V5RC',
  manualUrl: 'https://www.vexrobotics.com/v5rc-manual',
  qaUrl: 'https://events.vex.com/V5RC/2025-2026/QA',
  rules: _v5rc20252026Rules,
);

const List<RuleModel> _v5rc20242025Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Vertical expansion is limited', description: 'Vertical expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Keep Scoring Objects in the field', description: 'Keep Scoring Objects in the field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG5>', title: 'Each Robot gets one Ring as a preload', description: 'Each Robot gets one Ring as a preload', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6-R>', title: 'Possession is limited to two Rings', description: 'Possession is limited to two Rings', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6-G>', title: 'Possession is limited to one Mobile Goal', description: 'Possession is limited to one Mobile Goal', group: 'Specific Game Rules'),
  RuleModel(code: '<SG7>', title: 'Don\'t cross the Autonomous Line', description: 'Don\'t cross the Autonomous Line', group: 'Specific Game Rules'),
  RuleModel(code: '<SG8>', title: 'Engage with the Autonomous Line at your own risk', description: 'Engage with the Autonomous Line at your own risk', group: 'Specific Game Rules'),
  RuleModel(code: '<SG9>', title: 'Don\'t remove opponents from the Ladder', description: 'Don\'t remove opponents from the Ladder', group: 'Specific Game Rules'),
  RuleModel(code: '<SG10>', title: 'Alliance Wall Stakes are protected', description: 'Alliance Wall Stakes are protected', group: 'Specific Game Rules'),
  RuleModel(code: '<SG11>', title: 'Positive Corners are "safe" during the endgame.', description: 'Positive Corners are "safe" during the endgame.', group: 'Specific Game Rules'),
  // VURC General Rules
  RuleModel(code: '<VUG1>', title: 'Different expansion', description: 'Different expansion', group: 'VURC General Rules'),
  RuleModel(code: '<VUG2>', title: 'Different climbing', description: 'Different climbing', group: 'VURC General Rules'),
  RuleModel(code: '<VUG3>', title: 'Different autonomous', description: 'Different autonomous', group: 'VURC General Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'V5RC is a student-centered program', description: 'V5RC is a student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'The Robot must represent the skill level of the Team', description: 'The Robot must represent the skill level of the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Robots begin the Match in the starting volume', description: 'Robots begin the Match in the starting volume', group: 'General Rules'),
  RuleModel(code: '<G6>', title: 'Keep your Robots together', description: 'Keep your Robots together', group: 'General Rules'),
  RuleModel(code: '<G7>', title: 'Don\'t clamp your Robot to the Field', description: 'Don\'t clamp your Robot to the Field', group: 'General Rules'),
  RuleModel(code: '<G8>', title: 'Only Drive Team Members, and only in the Alliance Station', description: 'Only Drive Team Members, and only in the Alliance Station', group: 'General Rules'),
  RuleModel(code: '<G9>', title: 'Hands out of the field', description: 'Hands out of the field', group: 'General Rules'),
  RuleModel(code: '<G10>', title: 'Controllers must stay connected to the field', description: 'Controllers must stay connected to the field', group: 'General Rules'),
  RuleModel(code: '<G11>', title: 'Autonomous means “no humans', description: 'Autonomous means “no humans', group: 'General Rules'),
  RuleModel(code: '<G12>', title: 'All rules still apply in the Autonomous Period', description: 'All rules still apply in the Autonomous Period', group: 'General Rules'),
  RuleModel(code: '<G13>', title: 'Don\'t destroy other Robots', description: 'Don\'t destroy other Robots', group: 'General Rules'),
  RuleModel(code: '<G14>', title: 'Offensive Robots get the “benefit of the doubt', description: 'Offensive Robots get the “benefit of the doubt', group: 'General Rules'),
  RuleModel(code: '<G15>', title: 'You can\'t force an opponent into a penalty', description: 'You can\'t force an opponent into a penalty', group: 'General Rules'),
  RuleModel(code: '<G16>', title: 'No Holding for more than a 5-count', description: 'No Holding for more than a 5-count', group: 'General Rules'),
  RuleModel(code: '<G17>', title: 'Use Scoring Objects to play the game', description: 'Use Scoring Objects to play the game', group: 'General Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Be safe out there', description: 'Be safe out there', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  RuleModel(code: '<S3>', title: 'Stay inside the field', description: 'Stay inside the field', group: 'Safety Rules'),
  RuleModel(code: '<S4>', title: 'Wear safety glasses', description: 'Wear safety glasses', group: 'Safety Rules'),
  // VURC Robot Rules
  RuleModel(code: '<VUR1>', title: 'Teams may use two (2) Robots in each Match', description: 'Teams may use two (2) Robots in each Match', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR2>', title: 'Teams may use any official VEX Robotics products, other than the exceptions listed in the tables below, to construct their Robot', description: 'Teams may use any official VEX Robotics products, other than the exceptions listed in the tables below, to construct their Robot', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR3>', title: 'Fabricated Parts may be made by applying the following manufacturing processes to legal Raw Stock:', description: 'Fabricated Parts may be made by applying the following manufacturing processes to legal Raw Stock:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR4>', title: 'Fabricated Parts must be made from legal Raw Stock', description: 'Fabricated Parts must be made from legal Raw Stock', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR5>', title: 'The following material types are not considered Raw Stock, and are therefore not permitted:', description: 'The following material types are not considered Raw Stock, and are therefore not permitted:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR6>', title: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk to the event, other Teams, or Field Elements', description: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk to the event, other Teams, or Field Elements', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR7>', title: 'Fabricated Parts must be made by Team members', description: 'Fabricated Parts must be made by Team members', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR8>', title: 'Teams may use commercially available springs on their Robots', description: 'Teams may use commercially available springs on their Robots', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR9>', title: 'Teams may use commercially available fastener hardware on their Robot', description: 'Teams may use commercially available fastener hardware on their Robot', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR10>', title: 'Each Robot must utilize exactly one (1) V5 Robot Brain and up to two (2) V5 Robot Radios connected to a V5 Controller', description: 'Each Robot must utilize exactly one (1) V5 Robot Brain and up to two (2) V5 Robot Radios connected to a V5 Controller', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR11>', title: 'There is no restriction on the number of V5 Smart Motors (11W) [276-4840] and/or EXP Smart Motors (5', description: 'There is no restriction on the number of V5 Smart Motors (11W) [276-4840] and/or EXP Smart Motors (5', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR12>', title: 'There is no restriction on sensors and other Additional Electronics that Robots may use for sensing and processing, except as follows:', description: 'There is no restriction on sensors and other Additional Electronics that Robots may use for sensing and processing, except as follows:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR13>', title: 'Teams may utilize an unlimited amount of the following commercially available pneumatic components: cylinders, actuators, valves, gauges, storage tanks, regulators, manifolds, tubing, and solenoids', description: 'Teams may utilize an unlimited amount of the following commercially available pneumatic components: cylinders, actuators, valves, gauges, storage tanks, regulators, manifolds, tubing, and solenoids', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR14>', title: 'Teams may use commercially available bearings on their Robot', description: 'Teams may use commercially available bearings on their Robot', group: 'VURC Robot Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team\'s skill level', description: 'Robots must represent the Team\'s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'Robots must fit within an 18” x 18” x 18” volume', description: 'Robots must fit within an 18” x 18” x 18” volume', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Robots may only expand horizontally in one direction', description: 'Robots may only expand horizontally in one direction', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'Robots must be safe', description: 'Robots must be safe', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Robots are built from the VEX V5 system', description: 'Robots are built from the VEX V5 system', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Certain non-VEX components are allowed', description: 'Certain non-VEX components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Officially registered Team numbers must be displayed on Robot license plates', description: 'Officially registered Team numbers must be displayed on Robot license plates', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Let go of Scoring Objects after the Match', description: 'Let go of Scoring Objects after the Match', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Robots have one Brain', description: 'Robots have one Brain', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'Motors are limited', description: 'Motors are limited', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'Electrical power comes from VEX batteries only', description: 'Electrical power comes from VEX batteries only', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'No modifications to electronic or pneumatic components are allowed', description: 'No modifications to electronic or pneumatic components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'Most modifications to non-electrical components are allowed', description: 'Most modifications to non-electrical components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'Robots use VEXnet', description: 'Robots use VEXnet', group: 'Robot Rules'),
  RuleModel(code: '<R18>', title: 'Give the radio some space', description: 'Give the radio some space', group: 'Robot Rules'),
  RuleModel(code: '<R19>', title: 'A limited amount of custom plastic is allowed', description: 'A limited amount of custom plastic is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R20>', title: 'A limited amount of tape is allowed', description: 'A limited amount of tape is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R21>', title: 'Certain non-VEX fasteners are allowed', description: 'Certain non-VEX fasteners are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R22>', title: 'New VEX parts are legal', description: 'New VEX parts are legal', group: 'Robot Rules'),
  RuleModel(code: '<R23>', title: 'Pneumatics are limited', description: 'Pneumatics are limited', group: 'Robot Rules'),
  RuleModel(code: '<R24>', title: 'One or two Controllers per Robot', description: 'One or two Controllers per Robot', group: 'Robot Rules'),
  RuleModel(code: '<R25>', title: 'Custom V5 Smart Cables are allowed', description: 'Custom V5 Smart Cables are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R26>', title: 'Keep the power button accessible', description: 'Keep the power button accessible', group: 'Robot Rules'),
  RuleModel(code: '<R27>', title: 'Use a “Competition Template” for programming', description: 'Use a “Competition Template” for programming', group: 'Robot Rules'),
  RuleModel(code: '<R28>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All Scoring statuses are evaluated after the Match ends', description: 'All Scoring statuses are evaluated after the Match ends', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'Scoring of the Autonomous Bonus is evaluated immediately after the Autonomous Period ends (i', description: 'Scoring of the Autonomous Bonus is evaluated immediately after the Autonomous Period ends (i', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'A Ring is considered Scored on a Stake if it meets the following criteria:', description: 'A Ring is considered Scored on a Stake if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'A Ring is considered a Top Ring if it meets the following criteria:', description: 'A Ring is considered a Top Ring if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'A Mobile Goal is considered Placed in a Corner if it meets the following criteria:', description: 'A Mobile Goal is considered Placed in a Corner if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'A Mobile Goal that has been Placed will result in the following Corner modifiers to its Scored Rings:', description: 'A Mobile Goal that has been Placed will result in the following Corner modifiers to its Scored Rings:', group: 'Scoring Rules'),
  RuleModel(code: '<SC7>', title: 'A Robot is considered to have Climbed to a Level if it meets the following criteria:', description: 'A Robot is considered to have Climbed to a Level if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC8>', title: 'An Autonomous Win Point is awarded to any Alliance that ends the Autonomous Period with the following tasks completed, and that has not broken any rules during the Autonomous Period: At least three (3) Scored Rings A minimum of two (2) Stakes with at least(1) Ring Scored Neither Robot contacting / breaking the plane of the Starting Line One (1) Robot contacting the Ladder', description: 'An Autonomous Win Point is awarded to any Alliance that ends the Autonomous Period with the following tasks completed, and that has not broken any rules during the Autonomous Period: At least three (3) Scored Rings A minimum of two (2) Stakes with at least(1) Ring Scored Neither Robot contacting / breaking the plane of the Starting Line One (1) Robot contacting the Ladder', group: 'Scoring Rules'),
  RuleModel(code: '<SC9>', title: 'A High Stake bonus is available to an Alliance that ends the Match with a Ring Scored on the High Stake.', description: 'A High Stake bonus is available to an Alliance that ends the Match with a Ring Scored on the High Stake.', group: 'Scoring Rules'),
  // VURC Robot Skills Challenge Rules
  RuleModel(code: '<VURS1>', title: 'The VURC Robot Skills Challenge playing field layout differs from the layout for V5RC Robot Skills Matches, with the following modifications:', description: 'The VURC Robot Skills Challenge playing field layout differs from the layout for V5RC Robot Skills Matches, with the following modifications:', group: 'VURC Robot Skills Challenge Rules'),
  RuleModel(code: '<VURS2>', title: 'Both Robots must start the Robot Skills Match in legal starting positions for the red Alliance', description: 'Both Robots must start the Robot Skills Match in legal starting positions for the red Alliance', group: 'VURC Robot Skills Challenge Rules'),
  RuleModel(code: '<VURS3>', title: 'There are no preloads in VURC Robot Skills Matches', description: 'There are no preloads in VURC Robot Skills Matches', group: 'VURC Robot Skills Challenge Rules'),
  RuleModel(code: '<VURS4>', title: 'Each blue Ring only has a point value if:', description: 'Each blue Ring only has a point value if:', group: 'VURC Robot Skills Challenge Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'All rules from “The Game” section of the manual apply to the Robot Skills Challenge, unless otherwise specified in this section', description: 'All rules from “The Game” section of the manual apply to the Robot Skills Challenge, unless otherwise specified in this section', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Teams may play Robot Skills Matches on a first-come, first-served basis, or by a pre-scheduled method determined by the Event Partner', description: 'Teams may play Robot Skills Matches on a first-come, first-served basis, or by a pre-scheduled method determined by the Event Partner', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Robots must start the Robot Skills Match in a legal starting position for the red Alliance', description: 'Robots must start the Robot Skills Match in a legal starting position for the red Alliance', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'Teams may only utilize the blue Rings as Top Rings on Stakes', description: 'Teams may only utilize the blue Rings as Top Rings on Stakes', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC5>', title: 'Any red Ring Scored above a blue Ring on the same Stake will not have a point value', description: 'Any red Ring Scored above a blue Ring on the same Stake will not have a point value', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC6>', title: 'If any Ring is Scored on a Stake but does not have a point value based on rule <RSC4> or <RSC5>, no Ring on that Stake will earn points as a Top Ring', description: 'If any Ring is Scored on a Stake but does not have a point value based on rule <RSC4> or <RSC5>, no Ring on that Stake will earn points as a Top Ring', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC7>', title: 'No Corner Modifiers', description: 'No Corner Modifiers', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC8>', title: 'There is no requirement that Skills Challenge Fields have the same consistent modifications as the Head-to-Head Fields', description: 'There is no requirement that Skills Challenge Fields have the same consistent modifications as the Head-to-Head Fields', group: 'Robot Skills Challenge Rules'),
  // VURC Tournament Rules
  RuleModel(code: '<VUT1>', title: 'Instead of a 2-Team Alliance format, VEX U Matches will be played 1-Team vs', description: 'Instead of a 2-Team Alliance format, VEX U Matches will be played 1-Team vs', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT2>', title: 'Qualification Matches will be conducted in the same manner as in a V5RC tournament, but in the revised 1v1 format described in <VUT1>', description: 'Qualification Matches will be conducted in the same manner as in a V5RC tournament, but in the revised 1v1 format described in <VUT1>', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT3>', title: 'Elimination Matches will be conducted in the same manner as in a V5RC tournament, but without an Alliance Selection', description: 'Elimination Matches will be conducted in the same manner as in a V5RC tournament, but without an Alliance Selection', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT4>', title: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds (0:30)', description: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 30 seconds (0:30)', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT5>', title: 'The Driver Controlled Period is shortened to 90 seconds (1:30) and immediately follows the Autonomous Period', description: 'The Driver Controlled Period is shortened to 90 seconds (1:30) and immediately follows the Autonomous Period', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT6>', title: 'Each Robot is allowed up to three (3) Drive Team Members in the Alliance Station during a Match, as modified from <G8>', description: 'Each Robot is allowed up to three (3) Drive Team Members in the Alliance Station during a Match, as modified from <G8>', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT7>', title: 'VEX U Student eligibility', description: 'VEX U Student eligibility', group: 'VURC Tournament Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'Head Referees have ultimate and final authority on all gameplay ruling decisions during the competition', description: 'Head Referees have ultimate and final authority on all gameplay ruling decisions during the competition', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'The Drive Team is permitted to immediately appeal a Head Referee\'s ruling', description: 'The Drive Team is permitted to immediately appeal a Head Referee\'s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'A Team\'s Robot and/or Drive Team Member should attend every Match', description: 'A Team\'s Robot and/or Drive Team Member should attend every Match', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Robots at the field must be ready to play', description: 'Robots at the field must be ready to play', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Match replays are allowed, but rare', description: 'Match replays are allowed, but rare', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'Disqualifications', description: 'Disqualifications', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'Each Elimination Alliance gets one Time Out', description: 'Each Elimination Alliance gets one Time Out', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Be prepared for minor field variance', description: 'Be prepared for minor field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Fields may be repaired at the Event Partner\'s discretion', description: 'Fields may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'The red Alliance places last', description: 'The red Alliance places last', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Qualification Matches follow the Match schedule', description: 'Qualification Matches follow the Match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Each Team will have at least six Qualification Matches', description: 'Each Team will have at least six Qualification Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', description: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'Qualification Match tiebreakers', description: 'Qualification Match tiebreakers', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Send a Student representative to Alliance Selection', description: 'Send a Student representative to Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Each Team may only be invited once to join one Alliance', description: 'Each Team may only be invited once to join one Alliance', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Elimination Matches follow the Elimination Bracket', description: 'Elimination Matches follow the Elimination Bracket', group: 'Tournament Rules'),
  RuleModel(code: '<T20>', title: 'Elimination Matches are a blend of “Best of 1” and “Best of 3', description: 'Elimination Matches are a blend of “Best of 1” and “Best of 3', group: 'Tournament Rules'),
  RuleModel(code: '<T21>', title: 'Small tournaments may have fewer Alliances', description: 'Small tournaments may have fewer Alliances', group: 'Tournament Rules'),
  RuleModel(code: '<T22>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules'),
  RuleModel(code: '<T23>', title: 'There are three types of field control that may be used: A VEXnet Field Controller controlled by Tournament Manager, which connects to a Controller\'s competition port via ethernet cable', description: 'There are three types of field control that may be used: A VEXnet Field Controller controlled by Tournament Manager, which connects to a Controller\'s competition port via ethernet cable', group: 'Tournament Rules'),
  RuleModel(code: '<T24>', title: 'There are two types of Field Perimeter that may be used: VEX Metal Competition Field Perimeter (SKU 278-1501) VEX Portable Competition Field Perimeter (SKU 276-8242) See Appendix A for more details', description: 'There are two types of Field Perimeter that may be used: VEX Metal Competition Field Perimeter (SKU 278-1501) VEX Portable Competition Field Perimeter (SKU 276-8242) See Appendix A for more details', group: 'Tournament Rules'),
];

const _v5rc20242025Ruleset = GameRuleset(
  gameTitle: 'High Stakes',
  season: '2024-2025',
  program: 'V5RC',
  manualUrl: 'https://www.vexrobotics.com/v5rc-manual',
  qaUrl: 'https://events.vex.com/V5RC/2024-2025/QA',
  rules: _v5rc20242025Rules,
);

const List<RuleModel> _v5rc20232024Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Keep Triballs in the field', description: 'Keep Triballs in the field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Each Robot gets one Alliance Triball as a Preload', description: 'Each Robot gets one Alliance Triball as a Preload', group: 'Specific Game Rules'),
  RuleModel(code: '<SG5>', title: 'Stay away from nets on the Goals', description: 'Stay away from nets on the Goals', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6>', title: 'Match Load Triballs may be safely introduced during the Match under certain conditions', description: 'Match Load Triballs may be safely introduced during the Match under certain conditions', group: 'Specific Game Rules'),
  RuleModel(code: '<SG7>', title: 'Possession is limited to one (1) Triball', description: 'Possession is limited to one (1) Triball', group: 'Specific Game Rules'),
  RuleModel(code: '<SG8>', title: 'Stay out of your opponent\'s Goal unless they are Double-Zoned', description: 'Stay out of your opponent\'s Goal unless they are Double-Zoned', group: 'Specific Game Rules'),
  RuleModel(code: '<SG9>', title: 'Stay in your starting Zone during Autonomous', description: 'Stay in your starting Zone during Autonomous', group: 'Specific Game Rules'),
  RuleModel(code: '<SG10>', title: 'Enter the Neutral Zone during Autonomous at your own risk', description: 'Enter the Neutral Zone during Autonomous at your own risk', group: 'Specific Game Rules'),
  RuleModel(code: '<SG11>', title: 'Elevation is protected', description: 'Elevation is protected', group: 'Specific Game Rules'),
  // VAIRC General Rules
  RuleModel(code: '<VAIG1>', title: 'All <VUGx>, <SCx>, and <Sx> rules apply as written', description: 'All <VUGx>, <SCx>, and <Sx> rules apply as written', group: 'VAIRC General Rules'),
  RuleModel(code: '<VAIG2>', title: 'As noted by <G11>, Drive Team Members are not permitted to interact with their Robots in any way while they are operating autonomously (i', description: 'As noted by <G11>, Drive Team Members are not permitted to interact with their Robots in any way while they are operating autonomously (i', group: 'VAIRC General Rules'),
  RuleModel(code: '<VAIG3>', title: 'Just as VRC and VEX U Teams are responsible for the actions of their Robots during the Autonomous Period, VAIRC Teams are responsible for the actions of their Robots throughout the entirety of a VAIRC Match', description: 'Just as VRC and VEX U Teams are responsible for the actions of their Robots during the Autonomous Period, VAIRC Teams are responsible for the actions of their Robots throughout the entirety of a VAIRC Match', group: 'VAIRC General Rules'),
  RuleModel(code: '<VAIG4>', title: 'This rule supersedes <SG8>', description: 'This rule supersedes <SG8>', group: 'VAIRC General Rules'),
  // VURC General Rules
  RuleModel(code: '<VUG1>', title: 'Different Starting Tiles', description: 'Different Starting Tiles', group: 'VURC General Rules'),
  RuleModel(code: '<VUG2>', title: 'Different Preloads', description: 'Different Preloads', group: 'VURC General Rules'),
  RuleModel(code: '<VUG3>', title: 'Different Autonomous zones', description: 'Different Autonomous zones', group: 'VURC General Rules'),
  RuleModel(code: '<VUG4>', title: 'Different Match Load introductions', description: 'Different Match Load introductions', group: 'VURC General Rules'),
  RuleModel(code: '<VUG5>', title: 'Different Match Load availability', description: 'Different Match Load availability', group: 'VURC General Rules'),
  RuleModel(code: '<VUG6>', title: 'Different Autonomous Win Point', description: 'Different Autonomous Win Point', group: 'VURC General Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'VRC is a student-centered program', description: 'VRC is a student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'The Robot must represent the skill level of the Team', description: 'The Robot must represent the skill level of the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Robots begin the Match in the starting volume', description: 'Robots begin the Match in the starting volume', group: 'General Rules'),
  RuleModel(code: '<G6>', title: 'Keep your Robots together', description: 'Keep your Robots together', group: 'General Rules'),
  RuleModel(code: '<G7>', title: 'Don\'t clamp your Robot to the field', description: 'Don\'t clamp your Robot to the field', group: 'General Rules'),
  RuleModel(code: '<G8>', title: 'Only Drivers, and only in the Alliance Station', description: 'Only Drivers, and only in the Alliance Station', group: 'General Rules'),
  RuleModel(code: '<G9>', title: 'Hands out of the field', description: 'Hands out of the field', group: 'General Rules'),
  RuleModel(code: '<G10>', title: 'Controllers must stay connected to the field', description: 'Controllers must stay connected to the field', group: 'General Rules'),
  RuleModel(code: '<G11>', title: 'Autonomous means “no humans', description: 'Autonomous means “no humans', group: 'General Rules'),
  RuleModel(code: '<G12>', title: 'All rules still apply in the Autonomous Period', description: 'All rules still apply in the Autonomous Period', group: 'General Rules'),
  RuleModel(code: '<G13>', title: 'Don\'t destroy other Robots', description: 'Don\'t destroy other Robots', group: 'General Rules'),
  RuleModel(code: '<G14>', title: 'Offensive Robots get the “benefit of the doubt', description: 'Offensive Robots get the “benefit of the doubt', group: 'General Rules'),
  RuleModel(code: '<G15>', title: 'You can\'t force an opponent into a penalty', description: 'You can\'t force an opponent into a penalty', group: 'General Rules'),
  RuleModel(code: '<G16>', title: 'No Holding for more than a 5-count', description: 'No Holding for more than a 5-count', group: 'General Rules'),
  RuleModel(code: '<G17>', title: 'Use Triballs to play the game', description: 'Use Triballs to play the game', group: 'General Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Be safe out there', description: 'Be safe out there', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  RuleModel(code: '<S3>', title: 'Stay inside the field', description: 'Stay inside the field', group: 'Safety Rules'),
  RuleModel(code: '<S4>', title: 'Wear safety glasses', description: 'Wear safety glasses', group: 'Safety Rules'),
  // VAIRC Robot Rules
  RuleModel(code: '<VAIR1>', title: 'All <VURx> rules apply as written', description: 'All <VURx> rules apply as written', group: 'VAIRC Robot Rules'),
  RuleModel(code: '<VAIR2>', title: 'Any components used for AI vision processing, such as those found in the VEX AI kit (276-8983), are considered standard Additional Electronics and must abide by <VUR12> as-written', description: 'Any components used for AI vision processing, such as those found in the VEX AI kit (276-8983), are considered standard Additional Electronics and must abide by <VUR12> as-written', group: 'VAIRC Robot Rules'),
  RuleModel(code: '<VAIR3>', title: 'Although VAIRC Crossover Teams are encouraged to build separate Robots from their Base Team counterparts, it is not required', description: 'Although VAIRC Crossover Teams are encouraged to build separate Robots from their Base Team counterparts, it is not required', group: 'VAIRC Robot Rules'),
  // VURC Robot Rules
  RuleModel(code: '<VUR1>', title: 'Teams may use two (2) Robots in each Match', description: 'Teams may use two (2) Robots in each Match', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR2>', title: 'Teams may use any official VEX Robotics products, other than the exceptions listed in the tables below, to construct their Robot', description: 'Teams may use any official VEX Robotics products, other than the exceptions listed in the tables below, to construct their Robot', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR3>', title: 'Fabricated Parts may be made by applying the following manufacturing processes to legal Raw Stock:', description: 'Fabricated Parts may be made by applying the following manufacturing processes to legal Raw Stock:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR4>', title: 'Fabricated Parts must be made from legal Raw Stock', description: 'Fabricated Parts must be made from legal Raw Stock', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR5>', title: 'The following material types are not considered Raw Stock, and are therefore not permitted:', description: 'The following material types are not considered Raw Stock, and are therefore not permitted:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR6>', title: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk to the event, other Teams, or Field Elements', description: 'Fabricated Parts may not be made from Raw Stock which poses a safety or damage risk to the event, other Teams, or Field Elements', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR7>', title: 'Fabricated Parts must be made by Team members', description: 'Fabricated Parts must be made by Team members', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR8>', title: 'Teams may use commercially-available springs on their Robots', description: 'Teams may use commercially-available springs on their Robots', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR9>', title: 'Teams may use commercially available fastener hardware on their Robot', description: 'Teams may use commercially available fastener hardware on their Robot', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR10>', title: 'Each Robot must utilize exactly one (1) V5 Robot Brain and up to two (2) V5 Robot Radios connected to a V5 Controller', description: 'Each Robot must utilize exactly one (1) V5 Robot Brain and up to two (2) V5 Robot Radios connected to a V5 Controller', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR11>', title: 'There is no restriction on the number of V5 Smart Motors (11W) [276-4840] and/or EXP Smart Motors (5', description: 'There is no restriction on the number of V5 Smart Motors (11W) [276-4840] and/or EXP Smart Motors (5', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR12>', title: 'There is no restriction on sensors and other Additional Electronics that Robots may use for sensing and processing, except as follows:', description: 'There is no restriction on sensors and other Additional Electronics that Robots may use for sensing and processing, except as follows:', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR13>', title: 'Teams may utilize an unlimited amount of the following commercially available pneumatic components: cylinders, actuators, valves, gauges, storage tanks, regulators, manifolds, tubing, and solenoids', description: 'Teams may utilize an unlimited amount of the following commercially available pneumatic components: cylinders, actuators, valves, gauges, storage tanks, regulators, manifolds, tubing, and solenoids', group: 'VURC Robot Rules'),
  RuleModel(code: '<VUR14>', title: 'Teams may use commercially available bearings on their Robot', description: 'Teams may use commercially available bearings on their Robot', group: 'VURC Robot Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team\'s skill level', description: 'Robots must represent the Team\'s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'Robots must fit within an 18” x 18” x 18” volume', description: 'Robots must fit within an 18” x 18” x 18” volume', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Robots must be safe', description: 'Robots must be safe', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'Robots are built from the VEX V5 system', description: 'Robots are built from the VEX V5 system', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Certain non-VEX components are allowed', description: 'Certain non-VEX components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Officially registered Team numbers must be displayed on Robot License Plates', description: 'Officially registered Team numbers must be displayed on Robot License Plates', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Let go of Triballs after the Match', description: 'Let go of Triballs after the Match', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Robots have one microcontroller', description: 'Robots have one microcontroller', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Motors are limited', description: 'Motors are limited', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'Electrical power comes from VEX batteries only', description: 'Electrical power comes from VEX batteries only', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'No modifications to electronic or pneumatic components are allowed', description: 'No modifications to electronic or pneumatic components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'Most modifications to non-electrical components are allowed', description: 'Most modifications to non-electrical components are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'Robots use VEXnet', description: 'Robots use VEXnet', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'Give the radio some space', description: 'Give the radio some space', group: 'Robot Rules'),
  RuleModel(code: '<R18>', title: 'A limited amount of custom plastic is allowed', description: 'A limited amount of custom plastic is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R19>', title: 'A limited amount of tape is allowed', description: 'A limited amount of tape is allowed', group: 'Robot Rules'),
  RuleModel(code: '<R20>', title: 'Certain non-VEX fasteners are allowed', description: 'Certain non-VEX fasteners are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R21>', title: 'New VEX parts are legal', description: 'New VEX parts are legal', group: 'Robot Rules'),
  RuleModel(code: '<R22>', title: 'Pneumatics are limited', description: 'Pneumatics are limited', group: 'Robot Rules'),
  RuleModel(code: '<R23>', title: 'One or two Controllers per Robot', description: 'One or two Controllers per Robot', group: 'Robot Rules'),
  RuleModel(code: '<R24>', title: 'Custom V5 Smart Cables are allowed', description: 'Custom V5 Smart Cables are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R25>', title: 'Keep the power button accessible', description: 'Keep the power button accessible', group: 'Robot Rules'),
  RuleModel(code: '<R26>', title: 'Use a “Competition Template” for programming', description: 'Use a “Competition Template” for programming', group: 'Robot Rules'),
  RuleModel(code: '<R27>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All Scoring statuses are evaluated after the Match ends', description: 'All Scoring statuses are evaluated after the Match ends', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'Scoring of the Autonomous Bonus is evaluated immediately after the Autonomous Period ends (i', description: 'Scoring of the Autonomous Bonus is evaluated immediately after the Autonomous Period ends (i', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'A Triball is considered Scored in a Goal if it meets the following criteria:', description: 'A Triball is considered Scored in a Goal if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'A Triball is considered Scored in an Offensive Zone if it meets the following criteria:', description: 'A Triball is considered Scored in an Offensive Zone if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'Alliance Triballs may be Scored in any Goal or Offensive Zone, and always count toward the same color Alliance as the Triball', description: 'Alliance Triballs may be Scored in any Goal or Offensive Zone, and always count toward the same color Alliance as the Triball', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'Elevation points are comparative, and are awarded based on the Elevation Tiers achieved by all Robots at the end of the Match', description: 'Elevation points are comparative, and are awarded based on the Elevation Tiers achieved by all Robots at the end of the Match', group: 'Scoring Rules'),
  RuleModel(code: '<SC7>', title: 'An Autonomous Win Point is awarded to any Alliance that ends the Autonomous Period with the following tasks completed:', description: 'An Autonomous Win Point is awarded to any Alliance that ends the Autonomous Period with the following tasks completed:', group: 'Scoring Rules'),
  // VURC Robot SKills Challenge Rules
  RuleModel(code: '<VURS1>', title: 'One Robot must start the Robot Skills Match in each set of Starting Tiles, as shown in Figure 42', description: 'One Robot must start the Robot Skills Match in each set of Starting Tiles, as shown in Figure 42', group: 'VURC Robot SKills Challenge Rules'),
  RuleModel(code: '<VURS2>', title: 'The field is set up the same as a standard Robot Skills Match', description: 'The field is set up the same as a standard Robot Skills Match', group: 'VURC Robot SKills Challenge Rules'),
  RuleModel(code: '<VURS3>', title: 'The Elevation Tier scoring listed in rule <RSC5> is used for both Robots', description: 'The Elevation Tier scoring listed in rule <RSC5> is used for both Robots', group: 'VURC Robot SKills Challenge Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'All rules from “The Game” section of the manual apply to the Robot Skills Challenge, unless otherwise specified', description: 'All rules from “The Game” section of the manual apply to the Robot Skills Challenge, unless otherwise specified', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Robots may start the Robot Skills Match on any legal Starting Tiles for either Alliance', description: 'Robots may start the Robot Skills Match on any legal Starting Tiles for either Alliance', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Teams may utilize the forty-four (44) Match Load Triballs within the guidelines set forth by <SG5>', description: 'Teams may utilize the forty-four (44) Match Load Triballs within the guidelines set forth by <SG5>', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'In Robot Skills Matches, Teams play as if they are on the red Alliance', description: 'In Robot Skills Matches, Teams play as if they are on the red Alliance', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC5>', title: 'Elevation points are awarded based on the Elevation Tier achieved by the Robot at the end of the Match', description: 'Elevation points are awarded based on the Elevation Tier achieved by the Robot at the end of the Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC6>', title: 'There is no requirement that Skills Challenge fields have the same consistent modifications as the Head-to-Head fields', description: 'There is no requirement that Skills Challenge fields have the same consistent modifications as the Head-to-Head fields', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC7>', title: 'Triballs which come to rest on top of the red Goal may not be retrieved by a Drive Team Member or Referee during the Match', description: 'Triballs which come to rest on top of the red Goal may not be retrieved by a Drive Team Member or Referee during the Match', group: 'Robot Skills Challenge Rules'),
  // VAIRC Tournament Rules
  RuleModel(code: '<VAIT1>', title: 'The following VEX U rules apply as written:', description: 'The following VEX U rules apply as written:', group: 'VAIRC Tournament Rules'),
  RuleModel(code: '<VAIT2>', title: 'VEX AI Robotics Competition Teams may consist of Students that fall into one of the following categories:', description: 'VEX AI Robotics Competition Teams may consist of Students that fall into one of the following categories:', group: 'VAIRC Tournament Rules'),
  RuleModel(code: '<VAIT3>', title: 'Students may only participate on one (1) VAIRC Team in a given season', description: 'Students may only participate on one (1) VAIRC Team in a given season', group: 'VAIRC Tournament Rules'),
  // VURC Tournament Rules
  RuleModel(code: '<VUT1>', title: 'Instead of a 2-Team Alliance format, VEX U Matches will be played 1-Team vs', description: 'Instead of a 2-Team Alliance format, VEX U Matches will be played 1-Team vs', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT2>', title: 'Qualification Matches will be conducted in the same manner as in a VRC tournament, but in the revised 1v1 format described in <VUT1>', description: 'Qualification Matches will be conducted in the same manner as in a VRC tournament, but in the revised 1v1 format described in <VUT1>', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT3>', title: 'Elimination Matches will be conducted in the same manner as in a VRC tournament, but without an Alliance Selection', description: 'Elimination Matches will be conducted in the same manner as in a VRC tournament, but without an Alliance Selection', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT4>', title: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 45 seconds (0:45)', description: 'The Autonomous Period at the beginning of each Head-to-Head Match will be 45 seconds (0:45)', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT5>', title: 'The Driver Controlled Period is shortened to 75 seconds (1:15) and immediately follows the Autonomous Period', description: 'The Driver Controlled Period is shortened to 75 seconds (1:15) and immediately follows the Autonomous Period', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT6>', title: 'Each Robot is allowed up to three (3) Drive Team Members in the Alliance Station during a Match, as modified from <G8>', description: 'Each Robot is allowed up to three (3) Drive Team Members in the Alliance Station during a Match, as modified from <G8>', group: 'VURC Tournament Rules'),
  RuleModel(code: '<VUT7>', title: 'VEX U Student eligibility', description: 'VEX U Student eligibility', group: 'VURC Tournament Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'Head Referees have ultimate and final authority on all gameplay ruling decisions during the competition', description: 'Head Referees have ultimate and final authority on all gameplay ruling decisions during the competition', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'The Drive Team is permitted to immediately appeal a Head Referee\'s ruling', description: 'The Drive Team is permitted to immediately appeal a Head Referee\'s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'A Team\'s Robot and/or Drive Team Member should attend every Match', description: 'A Team\'s Robot and/or Drive Team Member should attend every Match', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Robots at the field must be ready to play', description: 'Robots at the field must be ready to play', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Match replays are allowed, but rare', description: 'Match replays are allowed, but rare', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'Disqualifications', description: 'Disqualifications', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'Each Elimination Alliance gets one Time Out', description: 'Each Elimination Alliance gets one Time Out', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Be prepared for minor field variance', description: 'Be prepared for minor field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Fields may be repaired at the Event Partner\'s discretion', description: 'Fields may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'The red Alliance places last', description: 'The red Alliance places last', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Qualification Matches follow the Match schedule', description: 'Qualification Matches follow the Match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Each Team will have at least six Qualification Matches', description: 'Each Team will have at least six Qualification Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', description: 'Qualification Matches contribute to a Team\'s ranking for Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'Qualification Match tiebreakers', description: 'Qualification Match tiebreakers', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Send a Student representative to Alliance Selection', description: 'Send a Student representative to Alliance Selection', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Each Team may only be invited once to join one Alliance', description: 'Each Team may only be invited once to join one Alliance', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Elimination Matches follow the Elimination Bracket', description: 'Elimination Matches follow the Elimination Bracket', group: 'Tournament Rules'),
  RuleModel(code: '<T20>', title: 'Elimination Matches are a blend of “Best of 1” and “Best of 3', description: 'Elimination Matches are a blend of “Best of 1” and “Best of 3', group: 'Tournament Rules'),
  RuleModel(code: '<T21>', title: 'Small tournaments may have fewer Alliances', description: 'Small tournaments may have fewer Alliances', group: 'Tournament Rules'),
  RuleModel(code: '<T22>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules'),
  RuleModel(code: '<T23>', title: 'There are three types of field control that may be used: A VEXnet Field Controller controlled by Tournament Manager, which connects to a Controller\'s competition port via ethernet cable', description: 'There are three types of field control that may be used: A VEXnet Field Controller controlled by Tournament Manager, which connects to a Controller\'s competition port via ethernet cable', group: 'Tournament Rules'),
  RuleModel(code: '<T24>', title: 'There are two types of Field Perimeter that may be used: VEX Metal Competition Field Perimeter (SKU 278-1501) VEX Portable Competition Field Perimeter (SKU 276-8242) See Appendix A for more details', description: 'There are two types of Field Perimeter that may be used: VEX Metal Competition Field Perimeter (SKU 278-1501) VEX Portable Competition Field Perimeter (SKU 276-8242) See Appendix A for more details', group: 'Tournament Rules'),
];

const _v5rc20232024Ruleset = GameRuleset(
  gameTitle: 'Over Under',
  season: '2023-2024',
  program: 'V5RC',
  manualUrl: 'https://www.vexrobotics.com/v5rc-manual',
  qaUrl: 'https://events.vex.com/V5RC/2023-2024/QA',
  rules: _v5rc20232024Rules,
);

const List<RuleModel> _viqrc20262027Rules = [
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All scoring statuses are evaluated after the Match ends', description: 'All scoring statuses are evaluated after the Match ends', group: 'Scoring Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sc1'),
  RuleModel(code: '<SC2>', title: 'All scoring statuses are evaluated visually by a Head Referee', description: 'All scoring statuses are evaluated visually by a Head Referee', group: 'Scoring Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sc2'),
  RuleModel(code: '<SC3>', title: 'Scored Bean Bag in a Floor Goal criteria', description: 'Scored Bean Bag in a Floor Goal criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sc3'),
  RuleModel(code: '<SC4>', title: 'Scored Bean Bag in a L1, L2, or L3 Goal criteria', description: 'Scored Bean Bag in a L1, L2, or L3 Goal criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sc4'),
  RuleModel(code: '<SC5>', title: 'Scored Bean Bag on a L4 Goal criteria', description: 'Scored Bean Bag on a L4 Goal criteria', group: 'Scoring Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sc5'),
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg1'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg2'),
  RuleModel(code: '<SG3>', title: 'Vertical expansion is unlimited', description: 'Vertical expansion is unlimited', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg3'),
  RuleModel(code: '<SG4>', title: 'Keep Scoring Objects in the Field', description: 'Keep Scoring Objects in the Field', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg4'),
  RuleModel(code: '<SG5>', title: 'Each Robot gets one yellow Bean Bag as a Preload', description: 'Each Robot gets one yellow Bean Bag as a Preload', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg5'),
  RuleModel(code: '<SG6>', title: 'Possession is limited to one (1) Bean Bag', description: 'Possession is limited to one (1) Bean Bag', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg6'),
  RuleModel(code: '<SG7>', title: 'Using the Load Zone', description: 'Using the Load Zone', group: 'Specific Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#sg7'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Stay safe, don\'t damage the Field', description: 'Stay safe, don\'t damage the Field', group: 'Safety Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#s1'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#s2'),
  RuleModel(code: '<S3>', title: 'Each Student Team member must have a completed participant release form on file', description: 'Each Student Team member must have a completed participant release form on file', group: 'Safety Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#s3'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#g1'),
  RuleModel(code: '<G2>', title: 'VIQRC is a Student-centered program', description: 'VIQRC is a Student-centered program', group: 'General Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#g2'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#g3'),
  RuleModel(code: '<G4>', title: 'All work must represent the skill level of the Students on the Team', description: 'All work must represent the skill level of the Students on the Team', group: 'General Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#g4'),
  RuleModel(code: '<G5>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'General Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#g5'),
  // General Game Rules
  RuleModel(code: '<GG1>', title: 'Drivers drive your Robot, and stay in the Driver Station', description: 'Drivers drive your Robot, and stay in the Driver Station', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg1'),
  RuleModel(code: '<GG2>', title: 'A Team\'s Robot should attend every Match', description: 'A Team\'s Robot should attend every Match', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg2'),
  RuleModel(code: '<GG3>', title: 'Robots on the Field must be ready to play', description: 'Robots on the Field must be ready to play', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg3'),
  RuleModel(code: '<GG4>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg4'),
  RuleModel(code: '<GG5>', title: 'Match Replays are allowed, but rare', description: 'Match Replays are allowed, but rare', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg5'),
  RuleModel(code: '<GG6>', title: 'Disqualifications', description: 'Disqualifications', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg6'),
  RuleModel(code: '<GG7>', title: 'Time-outs', description: 'Time-outs', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg7'),
  RuleModel(code: '<GG8>', title: 'Keep your Robot together', description: 'Keep your Robot together', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg8'),
  RuleModel(code: '<GG9>', title: 'Don\'t damage the Field', description: 'Don\'t damage the Field', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg9'),
  RuleModel(code: '<GG10>', title: 'Handling the Robot mid-Match is allowed under certain circumstances', description: 'Handling the Robot mid-Match is allowed under certain circumstances', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg10'),
  RuleModel(code: '<GG11>', title: 'A Team\'s two Drivers switch controllers midway through the Match', description: 'A Team\'s two Drivers switch controllers midway through the Match', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg11'),
  RuleModel(code: '<GG12>', title: 'Don\'t start before the timer, and stop moving at the end of the Match', description: 'Don\'t start before the timer, and stop moving at the end of the Match', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg12'),
  RuleModel(code: '<GG13>', title: 'Ending a Match early', description: 'Ending a Match early', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg13'),
  RuleModel(code: '<GG14>', title: 'Drive Team Members are permitted to appeal the Head Referee\'s ruling', description: 'Drive Team Members are permitted to appeal the Head Referee\'s ruling', group: 'General Game Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/game/#gg14'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc1'),
  RuleModel(code: '<RSC2>', title: 'Scoring Robot Skills Matches', description: 'Scoring Robot Skills Matches', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc2'),
  RuleModel(code: '<RSC3>', title: 'Robot and Field setup for Robot Skills Matches', description: 'Robot and Field setup for Robot Skills Matches', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc3'),
  RuleModel(code: '<RSC4>', title: 'Loader and Driver differences', description: 'Loader and Driver differences', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc4'),
  RuleModel(code: '<RSC5>', title: 'Handling Robots during an Autonomous Coding Skills Match', description: 'Handling Robots during an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc5'),
  RuleModel(code: '<RSC6>', title: 'Starting an Autonomous Coding Skills Match', description: 'Starting an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc6'),
  RuleModel(code: '<RSC7>', title: 'Autonomous means “no humans”', description: 'Autonomous means “no humans”', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc7'),
  RuleModel(code: '<RSC8>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc8'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r1'),
  RuleModel(code: '<R2>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r2'),
  RuleModel(code: '<R3>', title: 'Robots must fit within an 11” x 20” x 15” volume', description: 'Robots must fit within an 11” x 20” x 15” volume', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r3'),
  RuleModel(code: '<R4>', title: 'License Plates', description: 'License Plates', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r4'),
  RuleModel(code: '<R5>', title: 'Let it go after the Match is over', description: 'Let it go after the Match is over', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r5'),
  RuleModel(code: '<R6>', title: 'Robots have one Brain', description: 'Robots have one Brain', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r6'),
  RuleModel(code: '<R7>', title: 'Keep the power button accessible', description: 'Keep the power button accessible', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r7'),
  RuleModel(code: '<R8>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r8'),
  RuleModel(code: '<R9>', title: 'Motors', description: 'Motors', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r9'),
  RuleModel(code: '<R10>', title: 'Batteries', description: 'Batteries', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r10'),
  RuleModel(code: '<R11>', title: 'One Controller per Robot', description: 'One Controller per Robot', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r11'),
  RuleModel(code: '<R12>', title: 'Robots are built from the VEX IQ product line', description: 'Robots are built from the VEX IQ product line', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r12'),
  RuleModel(code: '<R13>', title: 'Prohibited items', description: 'Prohibited items', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r13'),
  RuleModel(code: '<R14>', title: 'Legal Non-VEX IQ components', description: 'Legal Non-VEX IQ components', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r14'),
  RuleModel(code: '<R15>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r15'),
  RuleModel(code: '<R16>', title: 'Pneumatics', description: 'Pneumatics', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r16'),
  RuleModel(code: '<R17>', title: 'Modifications of parts', description: 'Modifications of parts', group: 'Robot Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/robot/#r17'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'Head Referees have ultimate and final authority on all gameplay and Robot ruling decisions', description: 'Head Referees have ultimate and final authority on all gameplay and Robot ruling decisions', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t1'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t2'),
  RuleModel(code: '<T3>', title: 'The Drive Team Members are permitted to immediately appeal the Head Referee\'s ruling', description: 'The Drive Team Members are permitted to immediately appeal the Head Referee\'s ruling', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t3'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t4'),
  RuleModel(code: '<T5>', title: 'Be prepared for minor Field variance', description: 'Be prepared for minor Field variance', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t5'),
  RuleModel(code: '<T6>', title: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', description: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t6'),
  RuleModel(code: '<T7>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t7'),
  RuleModel(code: '<T8>', title: 'Qualification Matches will occur according to the official Match Schedule', description: 'Qualification Matches will occur according to the official Match Schedule', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t8'),
  RuleModel(code: '<T9>', title: 'Each Team will be scheduled Qualification Matches as follows', description: 'Each Team will be scheduled Qualification Matches as follows', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t9'),
  RuleModel(code: '<T10>', title: 'Teams are ranked by their average Qualification Match scores', description: 'Teams are ranked by their average Qualification Match scores', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t10'),
  RuleModel(code: '<T11>', title: 'Qualification Match tiebreakers', description: 'Qualification Match tiebreakers', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t11'),
  RuleModel(code: '<T12>', title: 'How Alliances are formed for Teamwork Matches', description: 'How Alliances are formed for Teamwork Matches', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t12'),
  RuleModel(code: '<T13>', title: 'Teams playing in Finals Matches', description: 'Teams playing in Finals Matches', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t13'),
  RuleModel(code: '<T14>', title: 'Finals Match Schedule', description: 'Finals Match Schedule', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t14'),
  RuleModel(code: '<T15>', title: 'Skills Match Schedule', description: 'Skills Match Schedule', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t15'),
  RuleModel(code: '<T16>', title: 'No requirement that Skills Fields have the same modifications as the Teamwork Fields', description: 'No requirement that Skills Fields have the same modifications as the Teamwork Fields', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t16'),
  RuleModel(code: '<T17>', title: 'Skills Rankings at events', description: 'Skills Rankings at events', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t17'),
  RuleModel(code: '<T18>', title: 'Skills Rankings globally', description: 'Skills Rankings globally', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t18'),
  RuleModel(code: '<T19>', title: 'Robot Skills at League Events', description: 'Robot Skills at League Events', group: 'Tournament Rules', link: 'https://manuals.vex.com/iq/level-up/v2.2/event/#t19'),
];

const _viqrc20262027Ruleset = GameRuleset(
  gameTitle: 'Level Up',
  season: '2026-2027',
  program: 'VIQRC',
  version: 'Version 2.2',
  manualUrl: 'https://manuals.vex.com/iq/level-up/v2.2/game/',
  qaUrl: 'https://events.vex.com/VIQRC/2026-2027/QA',
  rules: _viqrc20262027Rules,
);

const List<RuleModel> _viqrc20252026Rules = [
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All scoring statuses are evaluated after the Match ends', description: 'All scoring statuses are evaluated after the Match ends', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'All scoring statuses are evaluated visually by a Head Referee', description: 'All scoring statuses are evaluated visually by a Head Referee', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'A Scoring Object can be Connected to another Scoring Object to form a Stack', description: 'A Scoring Object can be Connected to another Scoring Object to form a Stack', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'A Stack that includes more than one color of Scoring Object receives additional points', description: 'A Stack that includes more than one color of Scoring Object receives additional points', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'A Stack is considered Placed in a Goal if it meets all of the following criteria', description: 'A Stack is considered Placed in a Goal if it meets all of the following criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'Matching Goal bonus criteria', description: 'Matching Goal bonus criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC7>', title: 'Cleared Starting Pin criteria', description: 'Cleared Starting Pin criteria', group: 'Scoring Rules'),
  RuleModel(code: '<SC8>', title: 'Ending the Match in contact with Scoring Objects', description: 'Ending the Match in contact with Scoring Objects', group: 'Scoring Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Stay safe, don’t damage the Field', description: 'Stay safe, don’t damage the Field', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  RuleModel(code: '<S3>', title: 'Each Student Team member must have a completed participant release form on file', description: 'Each Student Team member must have a completed participant release form on file', group: 'Safety Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'VIQRC is a Student-centered program', description: 'VIQRC is a Student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'All work must represent the skill level of the Students on the Team', description: 'All work must represent the skill level of the Students on the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Each Student can only belong to one Team', description: 'Each Student can only belong to one Team', group: 'General Rules'),
  // General Game Rules
  RuleModel(code: '<GG1>', title: 'Drivers drive your Robot, and stay in the Driver Station', description: 'Drivers drive your Robot, and stay in the Driver Station', group: 'General Game Rules'),
  RuleModel(code: '<GG2>', title: 'A Team’s Robot should attend every Match', description: 'A Team’s Robot should attend every Match', group: 'General Game Rules'),
  RuleModel(code: '<GG3>', title: 'Robots on the Field must be ready to play', description: 'Robots on the Field must be ready to play', group: 'General Game Rules'),
  RuleModel(code: '<GG4>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Game Rules'),
  RuleModel(code: '<GG5>', title: 'Match replays are allowed, but rare', description: 'Match replays are allowed, but rare', group: 'General Game Rules'),
  RuleModel(code: '<GG6>', title: 'Disqualifications', description: 'Disqualifications', group: 'General Game Rules'),
  RuleModel(code: '<GG7>', title: 'Timeouts', description: 'Timeouts', group: 'General Game Rules'),
  RuleModel(code: '<GG8>', title: 'Keep your Robot together', description: 'Keep your Robot together', group: 'General Game Rules'),
  RuleModel(code: '<GG9>', title: 'Don’t damage the Field', description: 'Don’t damage the Field', group: 'General Game Rules'),
  RuleModel(code: '<GG10>', title: 'Handling the Robot mid-Match is allowed under certain circumstances', description: 'Handling the Robot mid-Match is allowed under certain circumstances', group: 'General Game Rules'),
  RuleModel(code: '<GG11>', title: 'A Team’s two Drivers switch Controllers midway through the Match', description: 'A Team’s two Drivers switch Controllers midway through the Match', group: 'General Game Rules'),
  RuleModel(code: '<GG12>', title: 'Don’t start before the timer, and stop moving at the end of the Match', description: 'Don’t start before the timer, and stop moving at the end of the Match', group: 'General Game Rules'),
  RuleModel(code: '<GG13>', title: 'Ending a Match early', description: 'Ending a Match early', group: 'General Game Rules'),
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Starting a Match', description: 'Starting a Match', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited', description: 'Horizontal expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Vertical expansion is unlimited', description: 'Vertical expansion is unlimited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Keep Scoring Objects in the Field', description: 'Keep Scoring Objects in the Field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG5>', title: 'Each Robot gets one Pin as a Preload', description: 'Each Robot gets one Pin as a Preload', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6>', title: 'Using the Load Zone', description: 'Using the Load Zone', group: 'Specific Game Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team’s skill level', description: 'Robots must represent the Team’s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Robots must fit within an 11” x 20” x 15” (279.4mm x 508mm x 381.0mm) volume', description: 'Robots must fit within an 11” x 20” x 15” (279.4mm x 508mm x 381.0mm) volume', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'Officially registered Team numbers must be displayed on Robot License Plates', description: 'Officially registered Team numbers must be displayed on Robot License Plates', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Let it go after the Match is over', description: 'Let it go after the Match is over', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Robots have one Brain', description: 'Robots have one Brain', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Keep the power button accessible', description: 'Keep the power button accessible', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Motors', description: 'Motors', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Batteries', description: 'Batteries', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'One Controller per Robot', description: 'One Controller per Robot', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'Robots are built from the VEX IQ product line', description: 'Robots are built from the VEX IQ product line', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'Prohibited items', description: 'Prohibited items', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'Legal Non-VEX IQ components', description: 'Legal Non-VEX IQ components', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R18>', title: 'Pneumatics', description: 'Pneumatics', group: 'Robot Rules'),
  RuleModel(code: '<R19>', title: 'Modifications of parts', description: 'Modifications of parts', group: 'Robot Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Scoring Robot Skills Matches', description: 'Scoring Robot Skills Matches', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Robot and Field setup for Robot Skills Matches', description: 'Robot and Field setup for Robot Skills Matches', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'Loader and Driver differences', description: 'Loader and Driver differences', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC5>', title: 'Handling Robots during an Autonomous Coding Skills Match', description: 'Handling Robots during an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC6>', title: 'Starting an Autonomous Coding Skills Match', description: 'Starting an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC7>', title: 'Autonomous means “no humans”', description: 'Autonomous means “no humans”', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC8>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'The Head Referee has final authority on all gameplay and Robot ruling decisions', description: 'The Head Referee has final authority on all gameplay and Robot ruling decisions', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'Drive Team Members are permitted to immediately appeal the Head Referee’s ruling', description: 'Drive Team Members are permitted to immediately appeal the Head Referee’s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has final authority regarding all non-gameplay decisions', description: 'The Event Partner has final authority regarding all non-gameplay decisions', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'Be prepared for minor Field variance', description: 'Be prepared for minor Field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Fields and Field Elements may be repaired at the Event Partner’s discretion', description: 'Fields and Field Elements may be repaired at the Event Partner’s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Fields at an event must be consistent with each other', description: 'Fields at an event must be consistent with each other', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'Qualification Matches will occur according to the official Match schedule', description: 'Qualification Matches will occur according to the official Match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'Each Team will be scheduled Qualification Matches as follows', description: 'Each Team will be scheduled Qualification Matches as follows', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Teams are ranked by their average Qualification Match scores', description: 'Teams are ranked by their average Qualification Match scores', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Qualification Match tiebreakers', description: 'Qualification Match tiebreakers', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'How Alliances are formed for Teamwork Challenge Matches', description: 'How Alliances are formed for Teamwork Challenge Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Teams playing in Finals Matches', description: 'Teams playing in Finals Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Finals Match schedule', description: 'Finals Match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Robot Skills Match schedule', description: 'Robot Skills Match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'No requirement that Skills Fields have the same modifications as Teamwork Fields', description: 'No requirement that Skills Fields have the same modifications as Teamwork Fields', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Skills rankings at events', description: 'Skills rankings at events', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Skills rankings globally', description: 'Skills rankings globally', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Robot Skills at league events', description: 'Robot Skills at league events', group: 'Tournament Rules'),
];

const _viqrc20252026Ruleset = GameRuleset(
  gameTitle: 'Mix & Match',
  season: '2025-2026',
  program: 'VIQRC',
  manualUrl: 'https://www.vexrobotics.com/viqrc-manual',
  qaUrl: 'https://events.vex.com/VIQRC/2025-2026/QA',
  rules: _viqrc20252026Rules,
);

const List<RuleModel> _viqrc20242025Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Pre-match setup', description: 'Pre-match setup', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Robot expansion is limited', description: 'Robot expansion is limited', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Keep Balls in the Field', description: 'Keep Balls in the Field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Using the Loading Station', description: 'Using the Loading Station', group: 'Specific Game Rules'),
  RuleModel(code: '<SG5>', title: 'Loading during the Rapid Load Period', description: 'Loading during the Rapid Load Period', group: 'Specific Game Rules'),
  RuleModel(code: '<SG6>', title: 'Retrieving Balls from the Pickup Zone', description: 'Retrieving Balls from the Pickup Zone', group: 'Specific Game Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'VIQRC is a student-centered program', description: 'VIQRC is a student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'The Robot must represent the skill level of the Team', description: 'The Robot must represent the skill level of the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Robots begin the Match in the starting size', description: 'Robots begin the Match in the starting size', group: 'General Rules'),
  RuleModel(code: '<G6>', title: 'Keep your Robot together', description: 'Keep your Robot together', group: 'General Rules'),
  RuleModel(code: '<G7>', title: 'Don\'t damage the Field', description: 'Don\'t damage the Field', group: 'General Rules'),
  RuleModel(code: '<G8>', title: 'Drivers drive your Robot, and stay in the Driver Station', description: 'Drivers drive your Robot, and stay in the Driver Station', group: 'General Rules'),
  RuleModel(code: '<G9>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Rules'),
  RuleModel(code: '<G10>', title: 'Handling the Robot mid-match is allowed under certain circumstances', description: 'Handling the Robot mid-match is allowed under certain circumstances', group: 'General Rules'),
  RuleModel(code: '<G11>', title: 'A Team\'s two Drivers switch Controllers midway through the Match', description: 'A Team\'s two Drivers switch Controllers midway through the Match', group: 'General Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Stay safe, don\'t damage the Field', description: 'Stay safe, don\'t damage the Field', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team\'s skill level', description: 'Robots must represent the Team\'s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'Starting configuration', description: 'Starting configuration', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Prohibited items', description: 'Prohibited items', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'VEX IQ product line', description: 'VEX IQ product line', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Non-VEX IQ components', description: 'Non-VEX IQ components', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Officially registered Team numbers must be displayed on Robot License Plates', description: 'Officially registered Team numbers must be displayed on Robot License Plates', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Let it go after the Match is over', description: 'Let it go after the Match is over', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Robot Brain', description: 'Robot Brain', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Motors', description: 'Motors', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'Batteries', description: 'Batteries', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'Modifications of parts', description: 'Modifications of parts', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'Pneumatics', description: 'Pneumatics', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All Scoring statuses are evaluated after the Match ends, once all Balls, Field Elements, and Robots on the Field come to rest', description: 'All Scoring statuses are evaluated after the Match ends, once all Balls, Field Elements, and Robots on the Field come to rest', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'All Scoring statuses are evaluated visually by a Head Referee, to the best of their ability within the context of a given Match/event', description: 'All Scoring statuses are evaluated visually by a Head Referee, to the best of their ability within the context of a given Match/event', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'An Alliance Scores a Goal once a Ball is no longer in contact with a Robot and has fully passed through a Target (i', description: 'An Alliance Scores a Goal once a Ball is no longer in contact with a Robot and has fully passed through a Target (i', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'A Switch is Cleared once it has been struck by a Ball and is no longer parallel with the front face of the Goal Wall', description: 'A Switch is Cleared once it has been struck by a Ball and is no longer parallel with the front face of the Goal Wall', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'An Alliance receives credit for a Pass once both Robots independently contact a Ball before it leaves the Field', description: 'An Alliance receives credit for a Pass once both Robots independently contact a Ball before it leaves the Field', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'At the end of a Match, an Alliance cannot receive points for more Passes than Goals*', description: 'At the end of a Match, an Alliance cannot receive points for more Passes than Goals*', group: 'Scoring Rules'),
  RuleModel(code: '<SC7>', title: 'Rapid Relay is designed to be scored in “real-time” as the Match is being played', description: 'Rapid Relay is designed to be scored in “real-time” as the Match is being played', group: 'Scoring Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'The Head Referee has ultimate and final authority on all gameplay ruling decisions during the competition', description: 'The Head Referee has ultimate and final authority on all gameplay ruling decisions during the competition', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'The Drive Team Members are permitted to immediately appeal the Head Referee\'s ruling', description: 'The Drive Team Members are permitted to immediately appeal the Head Referee\'s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'Be at your match on time', description: 'Be at your match on time', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Robots at the field must be ready to play', description: 'Robots at the field must be ready to play', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Match Replays are allowed, but rare', description: 'Match Replays are allowed, but rare', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'Disqualifications', description: 'Disqualifications', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'Timeouts', description: 'Timeouts', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Be prepared for minor field variance', description: 'Be prepared for minor field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', description: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'Teamwork Matches', description: 'Teamwork Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Ending a Match early', description: 'Ending a Match early', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Practice Matches may be played at some events, but are not required', description: 'Practice Matches may be played at some events, but are not required', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Qualification Matches will occur according to the official match schedule', description: 'Qualification Matches will occur according to the official match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'Each Team will be scheduled Qualification Matches as follows', description: 'Each Team will be scheduled Qualification Matches as follows', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Teams are ranked by their average Qualification Match scores', description: 'Teams are ranked by their average Qualification Match scores', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Teams playing in Finals Matches', description: 'Teams playing in Finals Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Finals Match Schedule', description: 'Finals Match Schedule', group: 'Tournament Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Scoring Robot Skills Matches', description: 'Scoring Robot Skills Matches', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Robot Skills Field setup', description: 'Robot Skills Field setup', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'Loader differences', description: 'Loader differences', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC5>', title: 'Skills Ranking at events', description: 'Skills Ranking at events', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC6>', title: 'Skills Rankings Globally', description: 'Skills Rankings Globally', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC7>', title: 'Skills Match Schedule', description: 'Skills Match Schedule', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC8>', title: 'Handling Robots during an Autonomous Coding Skills Match', description: 'Handling Robots during an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC9>', title: 'Starting an Autonomous Coding Skills Match', description: 'Starting an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC10>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC11>', title: 'Robot Skills at League Events', description: 'Robot Skills at League Events', group: 'Robot Skills Challenge Rules'),
];

const _viqrc20242025Ruleset = GameRuleset(
  gameTitle: 'Rapid Relay',
  season: '2024-2025',
  program: 'VIQRC',
  manualUrl: 'https://www.vexrobotics.com/viqrc-manual',
  qaUrl: 'https://events.vex.com/VIQRC/2024-2025/QA',
  rules: _viqrc20242025Rules,
);

const List<RuleModel> _viqrc20232024Rules = [
  // Specific Game Rules
  RuleModel(code: '<SG1>', title: 'Pre-match setup', description: 'Pre-match setup', group: 'Specific Game Rules'),
  RuleModel(code: '<SG2>', title: 'Horizontal expansion is limited during a Match', description: 'Horizontal expansion is limited during a Match', group: 'Specific Game Rules'),
  RuleModel(code: '<SG3>', title: 'Keep Blocks in the Field', description: 'Keep Blocks in the Field', group: 'Specific Game Rules'),
  RuleModel(code: '<SG4>', title: 'Blocks are randomly loaded in the Supply Zone', description: 'Blocks are randomly loaded in the Supply Zone', group: 'Specific Game Rules'),
  // General Rules
  RuleModel(code: '<G1>', title: 'Treat everyone with respect', description: 'Treat everyone with respect', group: 'General Rules'),
  RuleModel(code: '<G2>', title: 'VIQRC is a student-centered program', description: 'VIQRC is a student-centered program', group: 'General Rules'),
  RuleModel(code: '<G3>', title: 'Use common sense', description: 'Use common sense', group: 'General Rules'),
  RuleModel(code: '<G4>', title: 'The Robot must represent the skill level of the Team', description: 'The Robot must represent the skill level of the Team', group: 'General Rules'),
  RuleModel(code: '<G5>', title: 'Robots begin the Match in the starting size', description: 'Robots begin the Match in the starting size', group: 'General Rules'),
  RuleModel(code: '<G6>', title: 'Keep your Robot together', description: 'Keep your Robot together', group: 'General Rules'),
  RuleModel(code: '<G7>', title: 'Don\'t damage the Field', description: 'Don\'t damage the Field', group: 'General Rules'),
  RuleModel(code: '<G8>', title: 'Drivers drive your Robot, and stay in the Driver Station', description: 'Drivers drive your Robot, and stay in the Driver Station', group: 'General Rules'),
  RuleModel(code: '<G9>', title: 'Hands out of the Field', description: 'Hands out of the Field', group: 'General Rules'),
  RuleModel(code: '<G10>', title: 'Handling the Robot mid-match is allowed under certain circumstances', description: 'Handling the Robot mid-match is allowed under certain circumstances', group: 'General Rules'),
  RuleModel(code: '<G11>', title: 'A Team\'s two Drivers switch Controllers midway through the Match', description: 'A Team\'s two Drivers switch Controllers midway through the Match', group: 'General Rules'),
  // Safety Rules
  RuleModel(code: '<S1>', title: 'Stay safe, don\'t damage the Field', description: 'Stay safe, don\'t damage the Field', group: 'Safety Rules'),
  RuleModel(code: '<S2>', title: 'Students must be accompanied by an Adult', description: 'Students must be accompanied by an Adult', group: 'Safety Rules'),
  // Robot Rules
  RuleModel(code: '<R1>', title: 'One Robot per Team', description: 'One Robot per Team', group: 'Robot Rules'),
  RuleModel(code: '<R2>', title: 'Robots must represent the Team\'s skill level', description: 'Robots must represent the Team\'s skill level', group: 'Robot Rules'),
  RuleModel(code: '<R3>', title: 'Robots must pass inspection', description: 'Robots must pass inspection', group: 'Robot Rules'),
  RuleModel(code: '<R4>', title: 'Starting configuration', description: 'Starting configuration', group: 'Robot Rules'),
  RuleModel(code: '<R5>', title: 'Prohibited items', description: 'Prohibited items', group: 'Robot Rules'),
  RuleModel(code: '<R6>', title: 'VEX IQ product line', description: 'VEX IQ product line', group: 'Robot Rules'),
  RuleModel(code: '<R7>', title: 'Non-VEX IQ components', description: 'Non-VEX IQ components', group: 'Robot Rules'),
  RuleModel(code: '<R8>', title: 'Decorations are allowed', description: 'Decorations are allowed', group: 'Robot Rules'),
  RuleModel(code: '<R9>', title: 'Officially registered Team numbers must be displayed on Robot License Plates', description: 'Officially registered Team numbers must be displayed on Robot License Plates', group: 'Robot Rules'),
  RuleModel(code: '<R10>', title: 'Let it go after the Match is over', description: 'Let it go after the Match is over', group: 'Robot Rules'),
  RuleModel(code: '<R11>', title: 'Robot Brain', description: 'Robot Brain', group: 'Robot Rules'),
  RuleModel(code: '<R12>', title: 'Motors', description: 'Motors', group: 'Robot Rules'),
  RuleModel(code: '<R13>', title: 'Batteries', description: 'Batteries', group: 'Robot Rules'),
  RuleModel(code: '<R14>', title: 'Firmware', description: 'Firmware', group: 'Robot Rules'),
  RuleModel(code: '<R15>', title: 'Modifications of parts', description: 'Modifications of parts', group: 'Robot Rules'),
  RuleModel(code: '<R16>', title: 'Pneumatics', description: 'Pneumatics', group: 'Robot Rules'),
  RuleModel(code: '<R17>', title: 'There is a difference between accidentally and willfully violating a Robot rule', description: 'There is a difference between accidentally and willfully violating a Robot rule', group: 'Robot Rules'),
  // Scoring Rules
  RuleModel(code: '<SC1>', title: 'All Scoring statuses are evaluated after the Match ends, once all Scored Blocks, Field Elements, and Robots on the Field come to rest', description: 'All Scoring statuses are evaluated after the Match ends, once all Scored Blocks, Field Elements, and Robots on the Field come to rest', group: 'Scoring Rules'),
  RuleModel(code: '<SC2>', title: 'All Scoring statuses are evaluated visually by a Head Referee, to the best of their ability within the context of a given Match/event', description: 'All Scoring statuses are evaluated visually by a Head Referee, to the best of their ability within the context of a given Match/event', group: 'Scoring Rules'),
  RuleModel(code: '<SC3>', title: 'A Block is considered Scored in a Goal if it meets the following criteria:', description: 'A Block is considered Scored in a Goal if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC4>', title: 'A Goal is considered Uniform if it meets the following criteria:', description: 'A Goal is considered Uniform if it meets the following criteria:', group: 'Scoring Rules'),
  RuleModel(code: '<SC5>', title: 'A Height Bonus is awarded for the highest Fill Level shared by all three Goals', description: 'A Height Bonus is awarded for the highest Fill Level shared by all three Goals', group: 'Scoring Rules'),
  RuleModel(code: '<SC6>', title: 'Goal Scoring Examples:', description: 'Goal Scoring Examples:', group: 'Scoring Rules'),
  RuleModel(code: '<SC7>', title: 'Referees will verify if a Robot is Fully or Partially Parked by sliding a right-angle tool (such as a VEX IQ beam/plate) along the outside edge of the red PVC pipe or the Field Perimeter', description: 'Referees will verify if a Robot is Fully or Partially Parked by sliding a right-angle tool (such as a VEX IQ beam/plate) along the outside edge of the red PVC pipe or the Field Perimeter', group: 'Scoring Rules'),
  // Robot Skills Challenge Rules
  RuleModel(code: '<RSC1>', title: 'Standard rules apply in most cases', description: 'Standard rules apply in most cases', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC2>', title: 'Skills Scoring and Ranking at events', description: 'Skills Scoring and Ranking at events', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC3>', title: 'Skills Rankings Globally', description: 'Skills Rankings Globally', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC4>', title: 'Skills Match Schedule', description: 'Skills Match Schedule', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC5>', title: 'Handling Robots during an Autonomous Coding Skills Match', description: 'Handling Robots during an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC6>', title: 'Starting an Autonomous Coding Skills Match', description: 'Starting an Autonomous Coding Skills Match', group: 'Robot Skills Challenge Rules'),
  RuleModel(code: '<RSC7>', title: 'Skills Stop Time', description: 'Skills Stop Time', group: 'Robot Skills Challenge Rules'),
  // Tournament Rules
  RuleModel(code: '<T1>', title: 'The Head Referee has ultimate and final authority on all gameplay ruling decisions during the competition', description: 'The Head Referee has ultimate and final authority on all gameplay ruling decisions during the competition', group: 'Tournament Rules'),
  RuleModel(code: '<T2>', title: 'Head Referees must be qualified', description: 'Head Referees must be qualified', group: 'Tournament Rules'),
  RuleModel(code: '<T3>', title: 'The Drivers are permitted to immediately appeal the Head Referee\'s ruling', description: 'The Drivers are permitted to immediately appeal the Head Referee\'s ruling', group: 'Tournament Rules'),
  RuleModel(code: '<T4>', title: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', description: 'The Event Partner has ultimate authority regarding all non-gameplay decisions during an event', group: 'Tournament Rules'),
  RuleModel(code: '<T5>', title: 'Be at your match on time', description: 'Be at your match on time', group: 'Tournament Rules'),
  RuleModel(code: '<T6>', title: 'Robots at the field must be ready to play', description: 'Robots at the field must be ready to play', group: 'Tournament Rules'),
  RuleModel(code: '<T7>', title: 'Match Replays are allowed, but rare', description: 'Match Replays are allowed, but rare', group: 'Tournament Rules'),
  RuleModel(code: '<T8>', title: 'Disqualifications', description: 'Disqualifications', group: 'Tournament Rules'),
  RuleModel(code: '<T9>', title: 'Timeouts', description: 'Timeouts', group: 'Tournament Rules'),
  RuleModel(code: '<T10>', title: 'Be prepared for minor field variance', description: 'Be prepared for minor field variance', group: 'Tournament Rules'),
  RuleModel(code: '<T11>', title: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', description: 'Fields and Field Elements may be repaired at the Event Partner\'s discretion', group: 'Tournament Rules'),
  RuleModel(code: '<T12>', title: 'Teamwork Matches', description: 'Teamwork Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T13>', title: 'Ending a Match early', description: 'Ending a Match early', group: 'Tournament Rules'),
  RuleModel(code: '<T14>', title: 'Practice Matches may be played at some events, but are not required', description: 'Practice Matches may be played at some events, but are not required', group: 'Tournament Rules'),
  RuleModel(code: '<T15>', title: 'Qualification Matches will occur according to the official match schedule', description: 'Qualification Matches will occur according to the official match schedule', group: 'Tournament Rules'),
  RuleModel(code: '<T16>', title: 'Each Team will be scheduled Qualification Matches as follows', description: 'Each Team will be scheduled Qualification Matches as follows', group: 'Tournament Rules'),
  RuleModel(code: '<T17>', title: 'Teams are ranked by their average Qualification Match scores', description: 'Teams are ranked by their average Qualification Match scores', group: 'Tournament Rules'),
  RuleModel(code: '<T18>', title: 'Teams playing in Finals Matches', description: 'Teams playing in Finals Matches', group: 'Tournament Rules'),
  RuleModel(code: '<T19>', title: 'Finals Match Schedule', description: 'Finals Match Schedule', group: 'Tournament Rules'),
];

const _viqrc20232024Ruleset = GameRuleset(
  gameTitle: 'Full Volume',
  season: '2023-2024',
  program: 'VIQRC',
  manualUrl: 'https://www.vexrobotics.com/viqrc-manual',
  qaUrl: 'https://events.vex.com/VIQRC/2023-2024/QA',
  rules: _viqrc20232024Rules,
);

// VEX U (shares V5RC rules with VEX U specific rules prioritized)
GameRuleset _getVexURuleset(String season) {
  final v5 = _getV5rcRuleset(season);
  final vexuRules = v5.rules.where((r) => r.group.toLowerCase().contains('vex u') || r.group.toLowerCase().contains('vurc')).toList();
  final otherRules = v5.rules.where((r) => !r.group.toLowerCase().contains('vex u') && !r.group.toLowerCase().contains('vurc')).toList();
  return GameRuleset(
    gameTitle: '${v5.gameTitle} (VEX U)',
    season: v5.season,
    program: 'VEX U',
    version: v5.version,
    manualUrl: v5.manualUrl,
    qaUrl: 'https://events.vex.com/VEXU/${v5.season}/QA',
    rules: [...vexuRules, ...otherRules],
  );
}

// VEX AI (shares V5RC rules with VAIRC rules prioritized)
GameRuleset _getVexAiRuleset(String season) {
  final v5 = _getV5rcRuleset(season);
  final aiRules = v5.rules.where((r) => r.group.toLowerCase().contains('vairc') || r.group.toLowerCase().contains('vex ai') || r.code.contains('VAIC')).toList();
  final otherRules = v5.rules.where((r) => !r.group.toLowerCase().contains('vairc') && !r.group.toLowerCase().contains('vex ai') && !r.code.contains('VAIC')).toList();
  return GameRuleset(
    gameTitle: '${v5.gameTitle} (VEX AI)',
    season: v5.season,
    program: 'VEX AI',
    version: v5.version,
    manualUrl: v5.manualUrl,
    qaUrl: 'https://events.vex.com/VAIRC/${v5.season}/QA',
    rules: [...aiRules, ...otherRules],
  );
}

GameRuleset _getV5rcRuleset(String? season) {
  switch (season) {
    case '2023-2024':
      return _v5rc20232024Ruleset;
    case '2024-2025':
      return _v5rc20242025Ruleset;
    case '2025-2026':
      return _v5rc20252026Ruleset;
    case '2026-2027':
    default:
      return _v5rc20262027Ruleset;
  }
}

GameRuleset _getViqrcRuleset(String? season) {
  switch (season) {
    case '2023-2024':
      return _viqrc20232024Ruleset;
    case '2024-2025':
      return _viqrc20242025Ruleset;
    case '2025-2026':
      return _viqrc20252026Ruleset;
    case '2026-2027':
    default:
      return _viqrc20262027Ruleset;
  }
}

/// Registry for localized official VEX game rulesets keyed by
/// `"${languageCode}_${program}_${season}"` or `"${languageCode}_${countryCode}_${program}_${season}"`.
/// Official translated VEX rulesets can be registered here as they are imported.
final Map<String, GameRuleset> _localizedRulesetRegistry = {};

/// Default "Most Common Rule Violations" codes keyed by normalized season (`YYYY-YYYY`)
/// and normalized program (`V5RC`, `VIQRC`, `VEXU`, `VEXAI`).
///
/// `VEXU` and `VEXAI` inherit `V5RC` for the same season unless explicitly overridden.
/// Seasons/programs without an entry fall back to [kFallbackDefaultCommonRuleCodes].
const Map<String, Map<String, List<String>>>
    kDefaultCommonRuleCodesBySeasonAndProgram = {
  '2026-2027': {
    'V5RC': ['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16'],
    'VIQRC': ['GG11', 'SG6', 'SG7', 'GG4', 'GG12', 'SG4'],
  },
};

final _seasonYearRangeRegex = RegExp(r'\b(\d{4}-\d{4})\b');

String _normalizeSeasonKey(String? season) {
  final trimmed = (season ?? '').trim();
  if (trimmed.isEmpty) return '2026-2027';
  final match = _seasonYearRangeRegex.firstMatch(trimmed);
  if (match != null) return match.group(1)!;
  return trimmed;
}

/// Returns the default "Most Common Rule Violations" codes for [program] and [season].
///
/// `VEX U` and `VEX AI` inherit `V5RC` defaults for the same season unless
/// explicitly overridden in [kDefaultCommonRuleCodesBySeasonAndProgram].
List<String> getDefaultCommonRuleCodes(String? program, String? season) {
  final normSeason = _normalizeSeasonKey(season);
  final normProg = _normalizeProgramKey(program);
  final seasonDefaults = kDefaultCommonRuleCodesBySeasonAndProgram[normSeason];
  if (seasonDefaults != null) {
    final direct = seasonDefaults[normProg];
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }
    if (normProg == 'VEXU' || normProg == 'VEXAI') {
      final v5Defaults = seasonDefaults['V5RC'];
      if (v5Defaults != null && v5Defaults.isNotEmpty) {
        return v5Defaults;
      }
    }
  }
  return kFallbackDefaultCommonRuleCodes;
}

/// Registers a translated official VEX [GameRuleset] for a given [locale], [program], and [season].
void registerLocalizedRuleset({
  required Locale locale,
  required String program,
  required String season,
  required GameRuleset ruleset,
}) {
  final normProg = _normalizeProgramKey(program);
  final normSeason = _normalizeSeasonKey(season);
  if (locale.countryCode != null && locale.countryCode!.isNotEmpty) {
    _localizedRulesetRegistry[
        '${locale.languageCode}_${locale.countryCode}_${normProg}_$normSeason'] = ruleset;
  } else {
    _localizedRulesetRegistry['${locale.languageCode}_${normProg}_$normSeason'] = ruleset;
  }
}

String _normalizeProgramKey(String? program) {
  final prog = (program ?? 'V5RC').toUpperCase();
  if (prog.contains('IQ') || prog == 'VIQRC') return 'VIQRC';
  if (prog.contains('U') || prog == 'VEX U' || prog == 'VURC') return 'VEXU';
  if (prog.contains('AI') || prog == 'VEX AI' || prog == 'VAIRC') return 'VEXAI';
  return 'V5RC';
}

/// Retrieve the active [GameRuleset] for the current tournament program and season.
/// If a localized ruleset is registered for [locale], it is returned; otherwise
/// falls back to the canonical English VEX Game Manual ruleset.
GameRuleset getGameRuleset(String? program, String? season, {Locale? locale}) {
  final prog = (program ?? 'V5RC').toUpperCase();
  final normalizedSeason = _normalizeSeasonKey(season);
  final normProg = _normalizeProgramKey(prog);

  GameRuleset? base;
  if (locale != null) {
    if (locale.countryCode != null && locale.countryCode!.isNotEmpty) {
      final fullKey =
          '${locale.languageCode}_${locale.countryCode}_${normProg}_$normalizedSeason';
      base = _localizedRulesetRegistry[fullKey];
    }
    base ??=
        _localizedRulesetRegistry['${locale.languageCode}_${normProg}_$normalizedSeason'];
  }

  if (base == null) {
    if (prog.contains('IQ') || prog == 'VIQRC') {
      base = _getViqrcRuleset(normalizedSeason);
    } else if (prog.contains('U') || prog == 'VEX U' || prog == 'VURC') {
      base = _getVexURuleset(normalizedSeason);
    } else if (prog.contains('AI') || prog == 'VEX AI' || prog == 'VAIRC') {
      base = _getVexAiRuleset(normalizedSeason);
    } else {
      base = _getV5rcRuleset(normalizedSeason);
    }
  }

  if (base.defaultCommonRuleCodes.isNotEmpty) {
    return base;
  }
  return base.copyWith(
    defaultCommonRuleCodes: getDefaultCommonRuleCodes(normProg, base.season),
  );
}
