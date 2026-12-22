import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:work_management_client/main.dart';
import 'package:work_management_client/models/work_models.dart';

void main() {
  testWidgets(
      'Desktop Projects, Sites (with visits & site tasks), RBAC, and Tasks Board work end-to-end',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const WorkOpsApp());
    await tester.pumpAndSettle();

    // 1. Projects page (Admin sees all 5 projects + New Project CTA)
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(find.text('New Project'), findsOneWidget);
    expect(find.text('North Grid Telemetry Rollout'), findsOneWidget);

    // Open a Project -> see Tasks, Sites, People tabs
    await tester.tap(find.text('North Grid Telemetry Rollout'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sites (2)'), findsOneWidget);
    expect(find.textContaining('People (5)'), findsOneWidget);

    // Switch to Sites tab inside Project -> open Noida site -> verify site tasks + visits
    await tester.tap(find.textContaining('Sites (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Noida Sector 62 Plant A'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Site Tasks Only'), findsOneWidget);
    expect(find.textContaining('Site Visits (2)'), findsOneWidget);
    expect(find.text('Assign'), findsOneWidget);

    // 2. Switch role to Employee -> already on Projects tab, now filtered to assigned only
    await tester.tap(find.text('Role: Admin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview as Employee'));
    await tester.pumpAndSettle();

    expect(find.text('New Project'), findsNothing);
    expect(find.text('3 assigned projects'), findsOneWidget);

    // 3. Tasks Kanban Board -> open full Task Detail Page
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Board'), findsOneWidget);

    await tester.tap(find.byType(Draggable<WorkTask>).first);
    await tester.pumpAndSettle();
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('DATES & TIME'), findsOneWidget);
    expect(find.text('Comments (2)'), findsOneWidget);
  });

  testWidgets('Mobile Pixel viewport renders Projects, Sites, and Tasks cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const WorkOpsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(find.text('New Project'), findsOneWidget);

    await tester.tap(find.text('Sites'));
    await tester.pumpAndSettle();
    expect(find.text('Noida Sector 62 Plant A'), findsOneWidget);

    await tester.tap(find.text('Noida Sector 62 Plant A'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Site Tasks Only'), findsOneWidget);
    expect(find.textContaining('Site Visits (2)'), findsOneWidget);
  });
}
