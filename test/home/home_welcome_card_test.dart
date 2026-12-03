import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/features/home/presentation/widgets/home_welcome_card.dart';
import 'package:memorialkeeper/src/theme/theme.dart';

void main() {
  // Without EasyLocalization, `.tr()` returns the key, which is enough to
  // find the widgets.
  // The test font draws every glyph as a wide box, so untranslated keys need a
  // wide surface to avoid overflowing the button row.
  Future<void> pump(WidgetTester tester, HomeWelcomeCard card) {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(1600, 2400),
        builder: (context, child) => MaterialApp(
          // AppButton needs the app theme's color extension.
          theme: buildLightTheme(primaryColorHex: '#0D5C46'),
          home: Scaffold(body: SingleChildScrollView(child: card)),
        ),
      ),
    );
  }

  testWidgets('add button calls onAddMemorial', (tester) async {
    var added = 0;
    await pump(tester, HomeWelcomeCard(onAddMemorial: () => added++));

    expect(find.text('home.welcome_title'), findsOneWidget);
    await tester.tap(find.text('home.welcome_add_first'));
    expect(added, 1);
  });

  testWidgets('restore link only shows when signed out', (tester) async {
    var restored = 0;
    await pump(
      tester,
      HomeWelcomeCard(onAddMemorial: () {}, onRestore: () => restored++),
    );
    await tester.tap(find.text('home.welcome_restore'));
    expect(restored, 1);

    await pump(tester, HomeWelcomeCard(onAddMemorial: () {}));
    expect(find.text('home.welcome_restore'), findsNothing);
  });
}
