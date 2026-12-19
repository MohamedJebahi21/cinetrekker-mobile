import 'package:cinetrekker_android/shared/widgets/screenroom_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 393.0, 600.0, 1000.0]) {
    for (final scale in [0.85, 1.0, 1.3, 2.0]) {
      for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
        testWidgets('catalog fits width $width scale $scale $direction', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 900),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Directionality(
                  textDirection: direction,
                  child: Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(16),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = width >= 850 ? 4 : 2;
                          return Column(
                            children: [
                              ScreenroomSectionHeading(
                                title: 'Recently watched and saved titles',
                                actionLabel: 'View all titles',
                                onAction: () {},
                              ),
                              Expanded(
                                child: GridView.builder(
                                  gridDelegate: screenroomMediaGridDelegate(
                                    context,
                                    availableWidth: constraints.maxWidth,
                                    columns: columns,
                                  ),
                                  itemCount: 12,
                                  itemBuilder: (context, index) => ScreenroomMediaTile(
                                    title: index.isEven
                                        ? 'Spider-Man: Brand New Day and a very long title'
                                        : 'The Hunger Games: Sunrise on the Reaping',
                                    metadata: '2026 · Television series',
                                    rating: 8.4,
                                    rank: index + 1,
                                    onTap: () {},
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.drag(find.byType(GridView), const Offset(0, -500));
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
