import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/shared/widgets/wh_filter_bar.dart';

void main() {
  testWidgets('WHFilterBar opens Suggested By sheet, selects friend, and clears filter', (tester) async {
    String? selectedSuggestor;

    final suggestors = [
      const WHSuggestorOption(
        id: 'u1',
        username: 'rohit',
        displayName: 'Rohit D',
        count: 4,
        totalCount: 6,
      ),
      const WHSuggestorOption(
        id: 'u2',
        username: 'alex',
        displayName: 'Alex M',
        count: 0,
        totalCount: 2,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return WHFilterBar(
                search: '',
                onSearchChanged: (_) {},
                sortBy: 'loggedAt-desc',
                sortOptions: const [
                  WHSortOption(value: 'loggedAt-desc', label: 'Recently Logged'),
                ],
                onSortChanged: (_) {},
                typeFilter: null,
                onTypeFilterChanged: (_) {},
                suggestedByFilter: selectedSuggestor,
                onSuggestedByFilterChanged: (val) => setState(() => selectedSuggestor = val),
                suggestorOptions: suggestors,
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Suggested by'), findsOneWidget);

    await tester.tap(find.text('Suggested by'));
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED TO ME BY'), findsOneWidget);
    expect(find.text('All Friend Suggestions'), findsOneWidget);
    expect(find.text('Rohit D'), findsOneWidget);
    expect(find.text('@rohit'), findsOneWidget);
    expect(find.text('4'), findsAtLeastNWidgets(1));

    await tester.tap(find.text('Rohit D'));
    await tester.pumpAndSettle();

    expect(selectedSuggestor, 'u1');
    expect(find.text('From Rohit D'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(selectedSuggestor, isNull);
    expect(find.text('Suggested by'), findsOneWidget);
  });
}
