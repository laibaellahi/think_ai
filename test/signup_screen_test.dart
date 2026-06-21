import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_bot_app/screen/signup.dart';

void main() {

  /// Test Case 1: Invalid Email Validation
  testWidgets('Check invalid email validation',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: SignupScreen(),
          ),
        );

        // Enter Name
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Laiba',
        );

        // Invalid Email
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'invalidemail',
        );

        // Password
        await tester.enterText(
          find.byType(TextFormField).at(2),
          '123456',
        );

        // Confirm Password
        await tester.enterText(
          find.byType(TextFormField).at(3),
          '123456',
        );

        // Find button
        final signupButton = find.text('Create Account');

        // Scroll to button
        await tester.ensureVisible(signupButton);

        // Tap button
        await tester.tap(signupButton);
        await tester.pump();

        // Check validation
        expect(
          find.text('Please enter a valid email'),
          findsOneWidget,
        );
      });

  /// Test Case 2: Password Mismatch
  testWidgets('Check password mismatch validation',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: SignupScreen(),
          ),
        );

        // Name
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Laiba',
        );

        // Email
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'laiba@gmail.com',
        );

        // Password
        await tester.enterText(
          find.byType(TextFormField).at(2),
          '123456',
        );

        // Wrong confirm password
        await tester.enterText(
          find.byType(TextFormField).at(3),
          '654321',
        );

        final signupButton = find.text('Create Account');

        // Scroll
        await tester.ensureVisible(signupButton);

        // Tap button
        await tester.tap(signupButton);
        await tester.pump();

        // Check error
        expect(
          find.text('Passwords do not match'),
          findsOneWidget,
        );
      });

  /// Test Case 3: Signup Button Exists
  testWidgets('Check Create Account button exists',
          (WidgetTester tester) async {

        await tester.pumpWidget(
          const MaterialApp(
            home: SignupScreen(),
          ),
        );

        expect(
          find.text('Create Account'),
          findsOneWidget,
        );
      });
}