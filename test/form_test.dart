import 'package:fieldlog/main.dart';
import 'package:fieldlog/visits.dart' show Visits;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Recorder implements Visits {
  final calls = <List<String>>[];
  @override
  Future<int> save(
    String shop,
    String outcome,
    String note,
    DateTime time, {
    String? photo,
  }) async {
    calls.add([shop, outcome, note]);
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'requires shop and outcome, then saves locally before returning',
    (tester) async {
      final store = Recorder();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => LogVisit(store)),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save visit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save visit'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter a shop'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, ' Market ');
      await tester.tap(find.text('Follow up'));
      await tester.enterText(find.byType(TextField).last, 'Call tomorrow');
      await tester.ensureVisible(find.text('Save visit'));
      await tester.tap(find.text('Save visit'));

      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(store.calls.single, ['Market', 'Follow up', 'Call tomorrow']);
    },
  );
}
