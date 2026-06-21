import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_bot_app/screen/login.dart';

void main() {

  testWidgets('Check invalid email validation',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: LoginScreen(),
          ),
        );

        // Enter invalid email
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'invalidemail',
        );

        // Enter password
        await tester.enterText(
          find.byType(TextFormField).at(1),
          '123456',
        );

        // Find Login button
        final loginButton = find.text('Login');

        // Scroll to make button visible
        await tester.ensureVisible(loginButton);

        // Tap button
        await tester.tap(loginButton);
        await tester.pump();

        // Check validation error
        expect(
          find.text('Please enter a valid email'),
          findsOneWidget,
        );
      });

  testWidgets('Check password validation',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: LoginScreen(),
          ),
        );

        // Enter valid email
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'test@gmail.com',
        );

        // Enter short password
        await tester.enterText(
          find.byType(TextFormField).at(1),
          '123',
        );

        final loginButton = find.text('Login');

        // Scroll to button
        await tester.ensureVisible(loginButton);

        // Tap login
        await tester.tap(loginButton);
        await tester.pump();

        // Check validation message
        expect(
          find.text('Password must be at least 6 characters'),
          findsOneWidget,
        );
      });

  testWidgets('Check login button exists',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: LoginScreen(),
          ),
        );

        expect(find.text('Login'), findsOneWidget);
      });
}