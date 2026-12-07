import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_control/app/server.dart';
import 'package:smart_home_control/data/models.dart';
import 'package:smart_home_control/ui/format.dart';

void main() {
  group('Asia/Karachi time', () {
    test('server UTC shows as PKT, UTC+5', () {
      final utc = DateTime.utc(2026, 10, 14, 13, 42, 9);
      expect(fmtDateTime(utc), '14 Oct 2026  18:42:09');
    });

    test('a PKT calendar day starts at 19:00 UTC the day before', () {
      expect(
        karachiMidnightUtc(DateTime(2026, 10, 14)),
        DateTime.utc(2026, 10, 13, 19),
      );
    });
  });

  group('row parsing', () {
    test('switch row reads a one-to-one assignment as an object or a list', () {
      final base = {
        'board_id': 1,
        'channel_no': 2,
        'label': 'S2',
        'is_enabled': true,
        'last_confirmed_state': null,
        'last_confirmed_at': null,
      };
      expect(
        SwitchRow.fromRow({
          ...base,
          'appliance_assignments': {'appliance_id': 7},
        }).applianceId,
        7,
      );
      expect(
        SwitchRow.fromRow({
          ...base,
          'appliance_assignments': [
            {'appliance_id': 7},
          ],
        }).applianceId,
        7,
      );
      expect(
        SwitchRow.fromRow({...base, 'appliance_assignments': null}).applianceId,
        isNull,
      );
    });

    test('panel switch is controllable only when assigned and enabled', () {
      Map<String, dynamic> row({
        int? appliance,
        bool enabled = true,
      }) => {
        'board_id': 1,
        'board_name': 'Main Board',
        'hardware_code': 'DEMO-01',
        'channel_no': 1,
        'label': 'S1',
        'is_enabled': enabled,
        'last_confirmed_state': 'ON',
        'last_confirmed_at': '2026-10-14T13:40:00+00:00',
        'appliance_id': appliance,
        'appliance_name': appliance == null ? null : 'Ceiling Light',
        'appliance_type': appliance == null ? null : 'LIGHT',
      };
      expect(PanelSwitch.fromRow(row(appliance: 3)).controllable, isTrue);
      expect(PanelSwitch.fromRow(row()).controllable, isFalse);
      expect(
        PanelSwitch.fromRow(row(appliance: 3, enabled: false)).controllable,
        isFalse,
      );
    });

    test('access levels map to the ERD permissions', () {
      expect(AccessLevel.parse('ADMIN').canSetUp, isTrue);
      expect(AccessLevel.parse('POWER').canSetUp, isFalse);
      expect(AccessLevel.parse('POWER').canAssign, isTrue);
      expect(AccessLevel.parse('GENERAL').canAssign, isFalse);
      expect(AccessLevel.parse('GENERAL').seesAllLogs, isFalse);
    });
  });

  group('Server address', () {
    test('a bare laptop address gets http and the stack port', () {
      expect(Server.normalize(' 10.42.0.1 '), 'http://10.42.0.1:54321');
      expect(Server.normalize('192.168.1.10:8000'), 'http://192.168.1.10:8000');
    });

    test('hosted https keeps its default port', () {
      expect(
        Server.normalize('https://abc.supabase.co/'),
        'https://abc.supabase.co',
      );
    });

    test('junk is rejected', () {
      expect(Server.normalize(''), isNull);
      expect(Server.normalize('ftp://x'), isNull);
      expect(Server.normalize('http://'), isNull);
      expect(Server.normalize('not a host!!'), isNull);
    });
  });
}
