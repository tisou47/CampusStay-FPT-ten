import 'dart:convert';

import 'package:campusstay_student/api.dart';
import 'package:campusstay_student/common.dart';
import 'package:campusstay_student/screens/requests.dart';
// ignore: deprecated_member_use (MOB-26: material_ui would be a new dependency; the app still builds with 3.47)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Maintenance requests on the new model (spec 2026-12-07 §3) against a fake API (fictional data only): a student
// confirms a fix that waits for them, cancels only while it is Created, and reports one thing of their Room.

final calls = <String>[];
final bodies = <String, String>{};

void useApi(Map<String, Object?> routes) {
  calls.clear();
  bodies.clear();
  Api.client = MockClient((request) async {
    final path = request.url.path.replaceFirst(RegExp(r'^/api'), '');
    calls.add('${request.method} $path');
    bodies['${request.method} $path'] = request.body;
    final answer = routes['${request.method} $path'] ?? routes[path];
    if (answer == null) return http.Response(jsonEncode({'message': 'Not found'}), 404);
    return http.Response.bytes(utf8.encode(jsonEncode(answer)), 200, headers: {'content-type': 'application/json'});
  });
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: campusTheme(), scaffoldMessengerKey: messenger, home: screen));
  await tester.pumpAndSettle();
}

Map<String, Object?> request(String status, {bool toConfirm = false, bool mine = true}) => {
  'id': 'MR-000001',
  'title': 'Desk DESK-A101A',
  'status': status,
  'room': 'A-101',
  'reportedAt': '2026-12-01T03:00:00Z',
  'description': 'A leg is loose',
  'events': <Object>[],
  'reportedByYou': mine,
  'toConfirm': toConfirm,
};

void main() {
  testWidgets('a fixed request waiting for me shows only Confirm', (tester) async {
    useApi({
      '/maintenance-requests/MR-000001': request('Awaiting confirmation', toConfirm: true),
      'POST /maintenance-requests/MR-000001/confirm': <String, Object?>{},
    });
    await show(tester, const MaintenanceScreen(id: 'MR-000001'));
    expect(find.text('Confirm the fix'), findsOneWidget);
    expect(find.text('Not fixed yet'), findsNothing);
    expect(find.text('Cancel request'), findsNothing);
    await tester.tap(find.text('Confirm the fix'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /maintenance-requests/MR-000001/confirm'));
  });

  testWidgets('a request in progress cannot be cancelled', (tester) async {
    useApi({'/maintenance-requests/MR-000001': request('In progress')});
    await show(tester, const MaintenanceScreen(id: 'MR-000001'));
    expect(find.text('Cancel request'), findsNothing);
    expect(find.text('Confirm the fix'), findsNothing);
  });

  testWidgets('a Created request of mine is cancelled with a reason', (tester) async {
    useApi({
      '/maintenance-requests/MR-000001': request('Created'),
      'POST /maintenance-requests/MR-000001/cancel': <String, Object?>{},
    });
    await show(tester, const MaintenanceScreen(id: 'MR-000001'));
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Fixed it myself');
    await tester.tap(find.text('Cancel request').last);
    await tester.pumpAndSettle();
    expect(jsonDecode(bodies['POST /maintenance-requests/MR-000001/cancel']!), {'reason': 'Fixed it myself'});
  });

  testWidgets('a request the office opened in my Room is not mine to cancel', (tester) async {
    useApi({'/maintenance-requests/MR-000001': request('Created', mine: false)});
    await show(tester, const MaintenanceScreen(id: 'MR-000001'));
    expect(find.text('Cancel request'), findsNothing);
  });

  testWidgets('a new request names one thing of my Room; one with an open request cannot be picked', (tester) async {
    useApi({
      '/maintenance-requests/options': {
        'things': [
          {'kind': 'ITEM', 'id': '7', 'label': 'Desk DESK-A101A', 'labelVi': 'Bàn DESK-A101A', 'condition': 'USABLE'},
          {
            'kind': 'FIXTURE',
            'id': '3',
            'label': 'Washbasin',
            'labelVi': 'Lavabo',
            'condition': 'NEEDS_REPAIR',
            'openRequest': 'MR-000009',
          },
        ],
      },
    });
    await show(tester, const NewMaintenanceScreen());
    await tester.tap(find.text('Submit request'));
    await tester.pumpAndSettle();
    expect(find.text('Choose what needs repair.'), findsOneWidget);
    expect(calls.where((c) => c.startsWith('POST')), isEmpty);
    expect(find.textContaining('MR-000009'), findsOneWidget);
  });
}
