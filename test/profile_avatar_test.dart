import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/widgets/profile_avatar.dart';

void main() {
  testWidgets('guest avatar uses a fallback initial', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProfileAvatar(user: null))),
    );

    expect(find.text('G'), findsOneWidget);
  });
}
