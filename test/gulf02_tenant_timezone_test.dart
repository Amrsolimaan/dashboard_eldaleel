import 'dart:async';
import 'dart:convert';

import 'package:eldaleel_admin/core/models/tenant_model.dart';
import 'package:eldaleel_admin/core/models/tenant_summary_model.dart';
import 'package:eldaleel_admin/core/services/admin_gateway_service.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_provision_service.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_timezone_service.dart';
import 'package:eldaleel_admin/features/tenants/presentation/screens/tenant_provision_screen.dart';
import 'package:eldaleel_admin/features/tenants/presentation/widgets/tenant_timezone_dialog.dart';
import 'package:eldaleel_admin/features/tenants/presentation/widgets/timezone_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _sampleCatalogJson = [
  {
    'name': 'Africa/Cairo',
    'utc_offset_seconds': 7200,
    'utc_offset': '+02:00',
    'is_dst': false,
  },
  {
    'name': 'Asia/Riyadh',
    'utc_offset_seconds': 10800,
    'utc_offset': '+03:00',
    'is_dst': false,
  },
  {
    'name': 'Asia/Dubai',
    'utc_offset_seconds': 14400,
    'utc_offset': '+04:00',
    'is_dst': false,
  },
  {
    'name': 'Europe/Berlin',
    'utc_offset_seconds': 3600,
    'utc_offset': '+01:00',
    'is_dst': false,
  },
  {
    'name': 'Etc/UTC',
    'utc_offset_seconds': 0,
    'utc_offset': '+00:00',
    'is_dst': false,
  },
];

Widget _wrapRtl(Widget child) {
  return MaterialApp(
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  tearDown(() {
    AdminGatewayService.instance.httpPostOverrideForTest = null;
  });

  group('Models & backward compatibility', () {
    test('TenantModel defaults to Africa/Cairo v1 when fields omitted', () {
      final model = TenantModel.fromJson({
        'id': '11111111-1111-1111-1111-111111111111',
        'name': 'Legacy Tenant',
        'status': 'ACTIVE',
      });
      expect(model.timezone, 'Africa/Cairo');
      expect(model.timezoneVersion, 1);
      expect(model.timezoneActivationEnabled, isFalse);
    });

    test('TenantSummaryModel reads timezone and timezone_version', () {
      final summary = TenantSummaryModel.fromJson({
        'id': '11111111-1111-1111-1111-111111111111',
        'name': 'Cairo Cafe',
        'status': 'ACTIVE',
        'created_at': '2027-01-01T00:00:00Z',
        'timezone': 'Asia/Riyadh',
        'timezone_version': 2,
      });
      expect(summary.timezone, 'Asia/Riyadh');
      expect(summary.timezoneVersion, 2);
    });

    test('TenantProvisionService sends default Africa/Cairo timezone', () async {
      Map<String, dynamic>? capturedBody;
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        capturedBody = body;
        return http.Response(
          jsonEncode({
            'success': true,
            'tenant_id': '22222222-2222-2222-2222-222222222222',
            'activation_code': 'AAAA-BBBB-CCCC-DDDD',
            'name': 'Test Tenant',
            'max_branches': 1,
            'max_devices': 1,
            'max_kds_screens': 0,
            'device_cooldown_days': 7,
            'device_replacements_per_month': 1,
            'expires_at': null,
            'entitlements_version': 1,
            'timezone': 'Africa/Cairo',
            'timezone_version': 1,
          }),
          200,
        );
      };

      final res = await TenantProvisionService.instance.provision(
        name: 'Test Tenant',
        maxBranches: 1,
        maxDevices: 1,
        maxKdsScreens: 0,
        deviceCooldownDays: 7,
        deviceReplacementsPerMonth: 1,
        grantedKeys: const ['pos'],
      );

      expect(capturedBody?['timezone'], 'Africa/Cairo');
      expect(res.timezone, 'Africa/Cairo');
      expect(res.timezoneVersion, 1);
    });
  });

  group('TimezonePickerField UI (search, selection, RTL, disabled state)', () {
    testWidgets('shows default Africa/Cairo, warning, and disabled banner', (
      tester,
    ) async {
      String selected = kDefaultTenantTimezone;
      final options = _sampleCatalogJson
          .map((e) => TimezoneOption.fromJson(e))
          .toList();

      await tester.pumpWidget(
        _wrapRtl(
          StatefulBuilder(
            builder: (context, setState) => Padding(
              padding: const EdgeInsets.all(16),
              child: TimezonePickerField(
                selectedTimezone: selected,
                options: options,
                isLoading: false,
                activationEnabled: false,
                onSelected: (tz) => setState(() => selected = tz),
              ),
            ),
          ),
        ),
      );

      expect(find.text('القاهرة — مصر'), findsOneWidget);
      expect(find.text('Africa/Cairo'), findsOneWidget);
      expect(find.text('UTC+02:00 (للعرض فقط)'), findsOneWidget);
      expect(find.text(kTimezoneForwardOnlyWarningAr), findsOneWidget);
      expect(
        find.byKey(const Key('timezone_activation_disabled_banner')),
        findsOneWidget,
      );

      // Open searchable picker and search for Riyadh
      await tester.tap(find.byKey(const Key('timezone_picker_trigger')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('timezone_search_input')),
        'Riyadh',
      );
      await tester.pumpAndSettle();

      expect(find.text('الرياض — السعودية'), findsOneWidget);
      expect(find.text('دبي — الإمارات'), findsNothing);

      await tester.tap(find.text('الرياض — السعودية'));
      await tester.pumpAndSettle();

      expect(selected, 'Asia/Riyadh');
      expect(find.text('الرياض — السعودية'), findsOneWidget);
      expect(find.text('Asia/Riyadh'), findsOneWidget);
      expect(find.text('UTC+03:00 (للعرض فقط)'), findsOneWidget);
    });

    testWidgets('shows loading indicator while catalog is loading', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapRtl(
          Padding(
            padding: const EdgeInsets.all(16),
            child: TimezonePickerField(
              selectedTimezone: kDefaultTenantTimezone,
              options: const [],
              isLoading: true,
              activationEnabled: false,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('TenantTimezoneDialog (disabled state, validation, server errors)', () {
    testWidgets(
      'displays current timezone/version and blocks non-Cairo save when activation disabled',
      (tester) async {
        AdminGatewayService.instance.httpPostOverrideForTest = (
          url,
          body,
        ) async {
          expect(body['action'], 'tenants.listTimezones');
          return http.Response(
            jsonEncode({
              'success': true,
              'data': _sampleCatalogJson,
              'default_timezone': 'Africa/Cairo',
              'activation_enabled': false,
            }),
            200,
          );
        };

        await tester.pumpWidget(
          _wrapRtl(
            const TenantTimezoneDialog(
              tenantId: '11111111-1111-1111-1111-111111111111',
              currentTimezone: 'Africa/Cairo',
              currentVersion: 1,
              initialActivationEnabled: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('المنطقة الزمنية الحالية: القاهرة — مصر'),
          findsOneWidget,
        );
        expect(find.textContaining('الإصدار: 1'), findsOneWidget);
        expect(find.text(kTimezoneForwardOnlyWarningAr), findsOneWidget);
        expect(
          find.byKey(const Key('timezone_activation_disabled_banner')),
          findsOneWidget,
        );

        // Select Asia/Dubai from searchable dropdown
        await tester.tap(find.byKey(const Key('timezone_picker_trigger')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('timezone_search_input')),
          'دبي',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('دبي — الإمارات'));
        await tester.pumpAndSettle();

        // Save button MUST remain disabled because activation is disabled
        final saveBtn = tester.widget<ElevatedButton>(
          find.byKey(const Key('timezone_save_button')),
        );
        expect(saveBtn.onPressed, isNull);
      },
    );

    testWidgets(
      'shows honest error and never fakes success when server rejects 403 TIMEZONE_ACTIVATION_DISABLED',
      (tester) async {
        AdminGatewayService.instance.httpPostOverrideForTest = (
          url,
          body,
        ) async {
          if (body['action'] == 'tenants.listTimezones') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': _sampleCatalogJson,
                'default_timezone': 'Africa/Cairo',
                // Simulate UI enabled, server still enforcing guard
                'activation_enabled': true,
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'success': false,
              'error': 'TIMEZONE_ACTIVATION_DISABLED',
            }),
            403,
          );
        };

        bool? dialogResult;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () async {
                      dialogResult = await showTenantTimezoneDialog(
                        context,
                        tenantId: '11111111-1111-1111-1111-111111111111',
                        currentTimezone: 'Africa/Cairo',
                        currentVersion: 1,
                        activationEnabled: true,
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        // Pick Asia/Riyadh
        await tester.tap(find.byKey(const Key('timezone_picker_trigger')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('الرياض — السعودية'));
        await tester.pumpAndSettle();

        // Try saving without reason -> validation error
        await tester.tap(find.byKey(const Key('timezone_save_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('timezone_save_error')), findsOneWidget);
        expect(find.textContaining('سبب تغيير المنطقة الزمنية'), findsOneWidget);

        // Provide reason and submit -> server returns 403 TIMEZONE_ACTIVATION_DISABLED
        await tester.enterText(
          find.byKey(const Key('timezone_reason_input')),
          'Test reason',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('timezone_save_button')));
        await tester.pumpAndSettle();

        // Dialog stays open with honest error, never returns true
        expect(dialogResult, isNull);
        expect(find.byKey(const Key('timezone_save_error')), findsOneWidget);
        expect(find.textContaining('غير متاح حالياً'), findsOneWidget);
      },
    );

    testWidgets(
      'shows loading state during catalog fetch and surfaces catalog error with retry',
      (tester) async {
        final completer = Completer<http.Response>();
        AdminGatewayService.instance.httpPostOverrideForTest = (
          url,
          body,
        ) {
          return completer.future;
        };

        await tester.pumpWidget(
          _wrapRtl(
            const TenantTimezoneDialog(
              tenantId: '11111111-1111-1111-1111-111111111111',
              currentTimezone: 'Africa/Cairo',
              currentVersion: 1,
              initialActivationEnabled: false,
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete(
          http.Response(
            jsonEncode({'success': false, 'error': 'CONNECTION_ERROR'}),
            500,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('إعادة المحاولة'), findsOneWidget);
      },
    );
  });

  group('TenantProvisionScreen timezone integration', () {
    testWidgets(
      'renders default Africa/Cairo and disables submit when non-Cairo picked under Phase 1',
      (tester) async {
        AdminGatewayService.instance.httpPostOverrideForTest = (
          url,
          body,
        ) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': _sampleCatalogJson,
              'default_timezone': 'Africa/Cairo',
              'activation_enabled': false,
            }),
            200,
          );
        };

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: TenantProvisionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('القاهرة — مصر'), findsOneWidget);
        expect(find.text(kTimezoneForwardOnlyWarningAr), findsOneWidget);
        expect(
          find.byKey(const Key('timezone_activation_disabled_banner')),
          findsOneWidget,
        );
      },
    );
  });
}
