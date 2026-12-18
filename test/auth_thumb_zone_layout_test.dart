import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/auth/repositories/auth_repository.dart';
import 'package:watchhive_mobile/features/auth/screens/forgot_password_screen.dart';
import 'package:watchhive_mobile/features/auth/screens/login_screen.dart';
import 'package:watchhive_mobile/features/auth/screens/reset_password_screen.dart';
import 'package:watchhive_mobile/features/auth/screens/signup_screen.dart';
import 'package:watchhive_mobile/features/auth/screens/verify_email_screen.dart';
import 'package:watchhive_mobile/features/auth/providers/auth_provider.dart';

class _IdleAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(isAuthenticated: false);
}

class _FakeAuthRepository extends Fake implements AuthRepository {}

Widget _wrapWithSize(Widget child, Size size, {double keyboardInset = 0}) {
  return ProviderScope(
    overrides: [
      authStateProvider.overrideWith(_IdleAuthNotifier.new),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          viewInsets: EdgeInsets.only(bottom: keyboardInset),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  group('Auth Thumb-Zone Ergonomic Layout Tests', () {
    testWidgets('LoginScreen anchors header near top and CTAs in lower thumb zone without overflow', (tester) async {
      const tallSize = Size(412, 915);
      tester.view.physicalSize = tallSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapWithSize(const LoginScreen(), tallSize));
      await tester.pump();

      final headerCenter = tester.getCenter(find.text('Welcome back'));
      final ctaCenter = tester.getCenter(find.text('Send Login Code'));
      final googleCenter = tester.getCenter(find.textContaining('Google'));

      expect(headerCenter.dy, lessThan(tallSize.height * 0.45));
      expect(ctaCenter.dy, greaterThan(tallSize.height * 0.45));
      expect(googleCenter.dy, greaterThan(tallSize.height * 0.55));
      expect(tester.takeException(), isNull);
    });

    testWidgets('LoginScreen handles compact viewport with open keyboard safely', (tester) async {
      const compactSize = Size(360, 640);
      tester.view.physicalSize = compactSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapWithSize(const LoginScreen(), compactSize, keyboardInset: 260));
      await tester.pump();

      expect(find.text('Send Login Code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SignupScreen anchors Continue button in lower thumb zone', (tester) async {
      const tallSize = Size(412, 915);
      tester.view.physicalSize = tallSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapWithSize(const SignupScreen(), tallSize));
      await tester.pump();

      final headerCenter = tester.getCenter(find.text('Create account'));
      final ctaCenter = tester.getCenter(find.text('Continue with Email Code'));

      expect(headerCenter.dy, lessThan(tallSize.height * 0.45));
      expect(ctaCenter.dy, greaterThan(tallSize.height * 0.45));
      expect(tester.takeException(), isNull);
    });

    testWidgets('VerifyEmailScreen anchors OTP CTA in lower thumb zone', (tester) async {
      const tallSize = Size(412, 915);
      tester.view.physicalSize = tallSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapWithSize(const VerifyEmailScreen(initialEmail: 'bee@watchershive.com'), tallSize),
      );
      await tester.pump();

      final headerCenter = tester.getCenter(find.text('Enter 6-Digit Code'));
      final verifyCenter = tester.getCenter(find.text('Verify & Enter Hive'));

      expect(headerCenter.dy, lessThan(tallSize.height * 0.50));
      expect(verifyCenter.dy, greaterThan(tallSize.height * 0.55));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ForgotPasswordScreen & ResetPasswordScreen render without overflow on compact viewport', (tester) async {
      const compactSize = Size(360, 640);
      tester.view.physicalSize = compactSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapWithSize(const ForgotPasswordScreen(), compactSize));
      await tester.pump();
      expect(find.text('Send Reset Link'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(_wrapWithSize(const ResetPasswordScreen(), compactSize));
      await tester.pump();
      expect(find.text('Reset Password & Sign In'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
