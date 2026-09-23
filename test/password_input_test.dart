import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/widgets/password_input.dart';

void main() {
  testWidgets('password visibility is independent and preserves entered text', (
    tester,
  ) async {
    final password = TextEditingController(text: 'secret');
    final confirmation = TextEditingController(text: 'secret');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PasswordInput(controller: password, label: 'Password'),
              PasswordInput(
                controller: confirmation,
                label: 'Confirm password',
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .every((f) => f.obscureText),
      true,
    );
    await tester.tap(find.byTooltip('Show password').first);
    await tester.pump();
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields.first.obscureText, false);
    expect(fields.last.obscureText, true);
    expect(password.text, 'secret');
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).obscureText,
      true,
    );
    await tester.pumpWidget(const SizedBox());
    password.dispose();
    confirmation.dispose();
  });
}
