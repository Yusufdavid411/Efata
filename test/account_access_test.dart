import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:logistics_app/features/auth/login_support_screen.dart';
import 'package:logistics_app/core/services/account_access_service.dart';

void main() {
  testWidgets('sign-in help is available without an authenticated account', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginSupportScreen()));
    expect(
      find.text('You can get help here without signing in.'),
      findsOneWidget,
    );
    await tester.tap(find.text('My driver application was rejected'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('update your verification documents'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test(
    'rejected verification allows correction while account blocks remain enforced',
    () {
      for (final status in ['pending', 'incomplete', 'rejected', 'approved']) {
        expect(
          AccountAccess(
            role: 'driver',
            accountStatus: 'active',
            profileCompleted: true,
            driverVerificationStatus: status,
          ).isBlocked,
          isFalse,
          reason: status,
        );
      }
      expect(
        const AccountAccess(
          role: 'driver',
          accountStatus: 'active',
          profileCompleted: true,
          driverVerificationStatus: 'suspended',
        ).isBlocked,
        isTrue,
      );
      expect(
        const AccountAccess(
          role: 'driver',
          accountStatus: 'disabled',
          profileCompleted: true,
          driverVerificationStatus: 'approved',
        ).isBlocked,
        isTrue,
      );
    },
  );
}
