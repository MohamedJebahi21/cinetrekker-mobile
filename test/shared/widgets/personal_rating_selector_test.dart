import 'package:cinetrekker_android/shared/widgets/personal_rating_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('rating selection updates the displayed score', (tester) async {
    double rating = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return PersonalRatingSelector(
                value: rating,
                label: 'Your rating',
                noRatingLabel: 'No rating',
                onChanged: (value) => setState(() => rating = value),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('No rating'), findsOneWidget);
    await tester.tap(find.byTooltip('8.0 / 10'));
    await tester.pump();
    expect(rating, 8);
    expect(find.text('Your rating · 8.0 / 10'), findsOneWidget);
  });

  testWidgets('disabled selector does not change the rating', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PersonalRatingSelector(
            value: 5,
            label: 'Your rating',
            noRatingLabel: 'No rating',
            onChanged: null,
          ),
        ),
      ),
    );
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
  });
}
