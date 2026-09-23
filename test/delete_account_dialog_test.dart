import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/widgets/delete_account_dialog.dart';

Future<void> openDialog(
  WidgetTester tester,
  Future<void> Function(String, String, String?) action, {
  Set<String> providers = const {'password'},
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => DeleteAccountDialog(
                accountLabel: 'test@example.com',
                providers: providers,
                onDelete: action,
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'warning explains retained cloud data and only exact DELETE enables submission',
    (tester) async {
      var calls = 0;
      await openDialog(tester, (_, _, _) async => calls++);
      expect(
        find.textContaining('Your cloud tasks will NOT be deleted'),
        findsOneWidget,
      );
      final button = find.widgetWithText(
        FilledButton,
        'Verify and delete login',
      );
      for (final value in ['', 'delete', ' DELETE', 'DELETE ']) {
        await tester.enterText(find.byType(TextField).first, value);
        await tester.pump();
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
      }
      await tester.enterText(find.byType(TextField).first, 'DELETE');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(DeleteAccountDialog), findsNothing);
    },
  );

  testWidgets(
    'Google cancellation stays in dialog with visible error; retry success closes it',
    (tester) async {
      var calls = 0;
      await openDialog(tester, (text, provider, _) async {
        expect(text, 'DELETE');
        expect(provider, 'google.com');
        if (++calls == 1) {
          throw FirebaseAuthException(code: 'popup-closed-by-user');
        }
      }, providers: {'google.com'});
      await tester.enterText(find.byType(TextField).first, 'DELETE');
      await tester.pump();
      await tester.tap(find.text('Verify and delete login'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Verification cancelled.'), findsOneWidget);
      expect(find.byType(DeleteAccountDialog), findsOneWidget);
      await tester.tap(find.text('Verify and delete login'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byType(DeleteAccountDialog), findsNothing);
    },
  );

  testWidgets(
    'in-flight deletion disables cancellation and repeat submission',
    (tester) async {
      final gate = Completer<void>();
      await openDialog(tester, (_, _, _) => gate.future);
      await tester.enterText(find.byType(TextField).first, 'DELETE');
      await tester.pump();
      await tester.tap(find.text('Verify and delete login'));
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      gate.completeError(FirebaseAuthException(code: 'network-request-failed'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not confirm deletion.'),
        findsOneWidget,
      );
      expect(find.byType(DeleteAccountDialog), findsOneWidget);
    },
  );
}
