import 'package:cinetrekker_android/shared/widgets/skeleton_loaders.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Home loading placeholders fit narrow and large phones', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final size in [const Size(320, 640), const Size(393, 873)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: const Scaffold(
              body: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: HomeHeroSkeleton()),
                  SliverToBoxAdapter(child: PosterRailSkeleton()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
}
