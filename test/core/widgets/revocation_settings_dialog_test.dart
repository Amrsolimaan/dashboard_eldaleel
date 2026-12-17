import 'package:eldaleel_admin/core/widgets/revocation_settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const expectedLockDescription =
      'قفل الوضع الحالي (قراءة فقط): عند وصول قرار الإلغاء '
      'إلى إصدار يدعم هذا الوضع، يتم منع الوصول إلى نقطة البيع، '
      'مع إبقاء الأقسام الأخرى المتاحة وفق الصلاحيات المحفوظة '
      'على الجهاز قابلة للعرض. قد يختلف السلوك في الإصدارات '
      'القديمة التي لا تدعم هذا الوضع.';

  Future<RevocationSettingsResult? Function()> openDialog(
    WidgetTester tester, {
    String? currentMode,
    String? currentMessage,
    String? currentSupportContact,
  }) async {
    RevocationSettingsResult? captured;
    var resolved = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  captured = await showRevocationSettingsDialog(
                    context,
                    title: 'إعدادات الإلغاء',
                    currentMode: currentMode,
                    currentMessage: currentMessage,
                    currentSupportContact: currentSupportContact,
                  );
                  resolved = true;
                },
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    return () {
      expect(resolved, isTrue);
      return captured;
    };
  }

  group('A2 RevocationSettingsDialog (A2-T01..A2-T07)', () {
    testWidgets(
      'A2-T01..T05: LOCK_CURRENT_STATE displays updated description without old unimplemented warning or overpromises',
      (tester) async {
        await openDialog(tester, currentMode: 'LOCK_CURRENT_STATE');

        expect(find.text(expectedLockDescription), findsOneWidget);
        expect(find.textContaining('غير مُطبَّق بالكامل'), findsNothing);
        expect(
          find.textContaining('نفس سلوك "إظهار شاشة التفعيل"'),
          findsNothing,
        );
        // No overpromising of universal write protection or immediate offline delivery.
        expect(find.textContaining('جميع عمليات الكتابة'), findsNothing);
        expect(find.textContaining('فوراً دون اتصال'), findsNothing);
      },
    );

    testWidgets(
      'A2-T06: SHOW_ACTIVATION and FORCE_CLOSE hide LOCK_CURRENT_STATE description',
      (tester) async {
        await openDialog(tester, currentMode: 'SHOW_ACTIVATION');
        expect(find.text(expectedLockDescription), findsNothing);

        await tester.tap(find.text('إغلاق التطبيق تماماً'));
        await tester.pumpAndSettle();
        expect(find.text(expectedLockDescription), findsNothing);

        await tester.tap(find.text('قفل الوضع الحالي (قراءة فقط)'));
        await tester.pumpAndSettle();
        expect(find.text(expectedLockDescription), findsOneWidget);

        await tester.tap(find.text('إظهار شاشة التفعيل (الافتراضي)'));
        await tester.pumpAndSettle();
        expect(find.text(expectedLockDescription), findsNothing);
      },
    );

    testWidgets(
      'A2-T07: save preserves exact mode, custom message, and support contact; cancel returns null',
      (tester) async {
        expect(revocationModes, <String>[
          'SHOW_ACTIVATION',
          'LOCK_CURRENT_STATE',
          'FORCE_CLOSE',
        ]);

        final readSaved = await openDialog(
          tester,
          currentMode: 'SHOW_ACTIVATION',
          currentMessage: '  تم الإلغاء مؤقتاً  ',
          currentSupportContact: 'support@example.com',
        );

        await tester.tap(find.text('قفل الوضع الحالي (قراءة فقط)'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();

        final result = readSaved();
        expect(result, isNotNull);
        expect(result!.mode, 'LOCK_CURRENT_STATE');
        expect(result.message, 'تم الإلغاء مؤقتاً');
        expect(result.supportContact, 'support@example.com');

        // Cancel returns null.
        final readCancelled = await openDialog(tester, currentMode: 'FORCE_CLOSE');
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        expect(readCancelled(), isNull);
      },
    );
  });
}
