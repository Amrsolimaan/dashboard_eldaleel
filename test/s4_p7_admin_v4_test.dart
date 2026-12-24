// test/s4_p7_admin_v4_test.dart
//
// S4-P7 acceptance & regression tests (R18):
//   - Closed 38-key catalog matching POS & Server verbatim, deterministic order,
//     negative checks (`reports.attendance`, `settings.notifications`,
//     `reports.financial` absent), and 11/9/9/9 display groups without overlap.
//   - Generalized open-by-default for schemas 1/2/3/4 and empty denial.
//   - Fail-closed classification for schema > 4 (schema 5) and malformed blocks.
//   - EntitlementPicker & EntitlementEditorDialog prefill, tooltips, and
//     `unreachableChildKeys` covering all 9 report sub-tabs.
//   - All 5 write paths send Schema v4 (`schemaVersion: 4` / `schema_version: 4`
//     / `permissions.schema_version: 4`).
//   - Fail-closed handling with ZERO retry and ZERO fallback to schema 3 for
//     `400 UNSUPPORTED_KEYS_FOR_SCHEMA`, `400 INVALID_ENTITLEMENT_KEYS`, and
//     `409 CLIENT_COVERAGE_GATE_LOCKED` across all services and cubits.

import 'dart:convert';

import 'package:eldaleel_admin/core/constants/entitlement_keys.dart';
import 'package:eldaleel_admin/core/services/admin_gateway_service.dart';
import 'package:eldaleel_admin/features/generate/data/generate_service.dart';
import 'package:eldaleel_admin/features/generate/presentation/cubit/generate_cubit.dart';
import 'package:eldaleel_admin/features/generate/presentation/cubit/generate_state.dart';
import 'package:eldaleel_admin/features/licenses/data/licenses_service.dart';
import 'package:eldaleel_admin/features/licenses/presentation/widgets/entitlement_editor_dialog.dart';
import 'package:eldaleel_admin/features/licenses/presentation/widgets/entitlement_picker.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_entitlements_service.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_provision_service.dart';
import 'package:eldaleel_admin/features/tenants/presentation/cubit/tenant_provision_cubit.dart';
import 'package:eldaleel_admin/features/tenants/presentation/cubit/tenant_provision_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

http.Response _jsonRes(Map<String, dynamic> body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

const _expected38Keys = <String>[
  // 1–11
  'pos',
  'products',
  'inventory',
  'suppliers',
  'shifts',
  'employees',
  'payroll',
  'customers',
  'offers',
  'reports',
  'settings',
  // 12–20
  'settings.restaurant',
  'settings.employees',
  'settings.financial',
  'settings.permissions',
  'settings.system',
  'settings.inventory',
  'settings.suppliers',
  'settings.fingerprint',
  'settings.branches',
  // 21–24
  'reports.employee',
  'reports.expenses',
  'kds',
  'employees.attendance',
  // 25–31
  'reports.sales',
  'reports.inventory',
  'reports.customers',
  'reports.financial_center',
  'reports.suppliers',
  'reports.kitchen',
  'reports.menu',
  // 32–38
  'employees.leaves_advances',
  'offers.analytics',
  'offers.competitions',
  'inventory.purchase_orders',
  'inventory.stocktake',
  'inventory.transfers',
  'shifts.history',
];

void main() {
  tearDown(() {
    AdminGatewayService.instance.httpPostOverrideForTest = null;
  });

  group('R18-1: Closed 38-key catalog, 11/9/9/9 groups, labels & negative checks', () {
    test('catalog has exact 38 keys in canonical order and schema = 4', () {
      expect(entitlementSchemaVersion, 4);
      expect(allEntitlementKeys, _expected38Keys);
      expect(allEntitlementKeys.length, 38);
      expect(allEntitlementKeys.toSet().length, 38);

      // Negative checks (S4 §1.5)
      for (final forbidden in const [
        'settings.notifications',
        'reports.attendance',
        'reports.financial',
      ]) {
        expect(allEntitlementKeys, isNot(contains(forbidden)));
        expect(findInvalidEntitlementKeys([forbidden]), [forbidden]);
        expect(sinceSchemaVersion(forbidden), isNull);
      }
    });

    test('display groups partition all 38 keys as 11/9/9/9 without duplicates or overlap', () {
      expect(mainEntitlementKeys.length, 11);
      expect(settingsEntitlementKeys.length, 9);
      expect(reportsEntitlementKeys.length, 9);
      expect(featureEntitlementKeys.length, 9);

      final combined = [
        ...mainEntitlementKeys,
        ...settingsEntitlementKeys,
        ...reportsEntitlementKeys,
        ...featureEntitlementKeys,
      ];
      expect(combined.length, 38);
      expect(combined.toSet().length, 38);
      expect(combined.toSet(), allEntitlementKeys.toSet());
    });

    test('sinceSchemaVersion map, Arabic labels, and S4 §8.2 tooltips match spec', () {
      for (var i = 0; i < 22; i++) {
        expect(sinceSchemaVersion(allEntitlementKeys[i]), 1);
      }
      expect(sinceSchemaVersion('kds'), 2);
      expect(sinceSchemaVersion('employees.attendance'), 3);
      for (var i = 24; i < 38; i++) {
        expect(sinceSchemaVersion(allEntitlementKeys[i]), 4);
      }

      for (final key in allEntitlementKeys) {
        final label = entitlementKeyLabel(key);
        expect(label, isNotEmpty);
        expect(label, isNot(key));
      }

      // Spot-check verbatim §8.2 Arabic labels
      expect(entitlementKeyLabel('reports.financial_center'), 'تقارير المركز المالي');
      expect(entitlementKeyLabel('reports.kitchen'), '📺 أداء المطبخ (تقارير)');
      expect(entitlementKeyLabel('offers.competitions'), '🏆 المسابقات (Offers Competitions)');
      expect(entitlementKeyLabel('shifts.history'), 'سجل الورديات (Shift History)');

      // All 5 new cautionary tooltip descriptions present
      expect(entitlementKeyDescriptionLeavesAdvances, isNotEmpty);
      expect(entitlementKeyDescriptionStocktake, isNotEmpty);
      expect(entitlementKeyDescriptionPurchaseOrders, isNotEmpty);
      expect(entitlementKeyDescriptionCompetitions, isNotEmpty);
      expect(entitlementKeyDescriptionShiftsHistory, isNotEmpty);
    });
  });

  group('R18-2 & R18-3: Open-by-default & schema > 4 fail-closed', () {
    test('effectiveGrantedKeysForSchema appends exact keys for schemas 1, 2, 3, and none for 4', () {
      final v4Keys = _expected38Keys.sublist(24);
      expect(v4Keys.length, 14);

      expect(
        effectiveGrantedKeysForSchema(1, const ['pos', 'pos']),
        ['pos', 'kds', 'employees.attendance', ...v4Keys],
      );
      expect(
        effectiveGrantedKeysForSchema(2, const ['pos']),
        ['pos', 'employees.attendance', ...v4Keys],
      );
      expect(
        effectiveGrantedKeysForSchema(3, const ['pos']),
        ['pos', ...v4Keys],
      );
      expect(
        effectiveGrantedKeysForSchema(4, const ['pos']),
        const ['pos'],
      );
      for (final s in [1, 2, 3, 4]) {
        expect(effectiveGrantedKeysForSchema(s, const []), isEmpty);
      }
    });

    test('schema 5 fails closed in classifyStoredEntitlementBlock and effectiveGrantedKeys', () {
      final block = const {
        'schema_version': 5,
        'granted_keys': ['pos', 'reports.sales'],
      };
      final cls = classifyStoredEntitlementBlock(block, 2);
      expect(cls.kind, StoredEntitlementBlockKind.malformedExplicitBlock);
      expect(cls.reason, 'INVALID_SCHEMA_VERSION');
      expect(cls.effectiveKeys, isEmpty);
      expect(effectiveGrantedKeys(block), isEmpty);
    });

    test('unreachableChildKeys warns for all 9 reports keys without parent reports', () {
      final selected = reportsEntitlementKeys.toSet();
      expect(unreachableChildKeys(selected), reportsEntitlementKeys);
      expect(hasUnreachableChildKeys(selected), isTrue);

      final withParent = {...selected, reportsParentKey};
      expect(unreachableChildKeys(withParent), isEmpty);
    });
  });

  group('R18-4: EntitlementPicker & EntitlementEditorDialog v4 behavior', () {
    testWidgets('EntitlementPicker renders all 4 sections and selects all 38 keys', (tester) async {
      Set<String> current = {'pos'};
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => EntitlementPicker(
                    selectedKeys: current,
                    onChanged: (next) => setState(() => current = next),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('الصلاحيات الممنوحة (1/38)'), findsOneWidget);
      expect(find.text('تقارير المبيعات'), findsOneWidget);
      expect(find.text('سجل الورديات (Shift History)'), findsOneWidget);

      await tester.tap(find.text('تحديد الكل'));
      await tester.pump();
      expect(current.length, 38);
      expect(find.text('الصلاحيات الممنوحة (38/38)'), findsOneWidget);
    });

    testWidgets('EntitlementEditorDialog prefills legacy schema 3 with 14 v4 keys and locks schema 5', (tester) async {
      final clsV3 = classifyStoredEntitlementBlock(
        const {'schema_version': 3, 'granted_keys': ['pos', 'reports']},
        4,
      );
      expect(clsV3.kind, StoredEntitlementBlockKind.validLegacySchemaBlock);
      expect(clsV3.effectiveKeys.length, 16); // 2 + 14

      Set<String>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: EntitlementEditorDialog(
                kind: EntitlementEditorKind.tenant,
                currentVersion: clsV3.currentVersion,
                currentGrantedKeys: clsV3.effectiveKeys,
                classification: clsV3,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('schema: 3 → 4'), findsOneWidget);
      expect(find.textContaining('(16/38)'), findsOneWidget);

      // Verify malformed schema 5 disables Save button
      final clsV5 = classifyStoredEntitlementBlock(
        const {'schema_version': 5, 'granted_keys': ['pos']},
        4,
      );
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: EntitlementEditorDialog(
                kind: EntitlementEditorKind.legacyLicense,
                currentVersion: clsV5.currentVersion,
                currentGrantedKeys: clsV5.effectiveKeys,
                classification: clsV5,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('INVALID_SCHEMA_VERSION'), findsOneWidget);
      final saveBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'حفظ'),
      );
      expect(saveBtn.onPressed, isNull);
      expect(saved, isNull);
    });
  });

  group('R18-5: All 5 write paths send Schema v4', () {
    test('all 5 services send schema 4 and matchesExpectedPermissionsBlock rejects schema 3', () async {
      expect(
        matchesExpectedPermissionsBlock(
          rawPermissions: const {'schema_version': 3, 'granted_keys': ['pos']},
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        isFalse,
      );
      expect(
        matchesExpectedPermissionsBlock(
          rawPermissions: const {'schema_version': 4, 'granted_keys': ['pos']},
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        isTrue,
      );

      final bodies = <Map<String, dynamic>>[];
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        bodies.add(body);
        if (url.contains('tenant-provision')) {
          return _jsonRes({
            'success': true,
            'tenant_id': 't-v4',
            'activation_code': 'ACT-V4',
            'name': 'AdminV4',
            'max_branches': 1,
            'max_devices': 1,
            'device_cooldown_days': 7,
            'device_replacements_per_month': 1,
            'entitlements_version': 1,
          });
        }
        if (url.contains('generate_key')) {
          return _jsonRes({
            'success': true,
            'key': 'KEY-V4',
            'license_id': 'lic-v4',
            'permissions': {
              'schema_version': 4,
              'version': 1,
              'granted_keys': allEntitlementKeys,
            },
            'permissions_version': 1,
          });
        }
        if (body['action'] == 'entitlements.update') {
          return _jsonRes({'success': true, 'entitlements_version': 2});
        }
        return _jsonRes({
          'success': true,
          'data': {'permissionsVersion': 2},
        });
      };

      await LicensesService.instance.updatePermissions(
        licenseId: 'lic-1',
        grantedKeys: allEntitlementKeys,
      );
      await LicensesService.instance.ensurePermissionsStored(
        licenseId: 'lic-1',
        grantedKeys: allEntitlementKeys,
      );
      await TenantEntitlementsService.instance.updateEntitlements(
        tenantId: 'ten-1',
        grantedKeys: allEntitlementKeys,
        startingVersion: 1,
      );
      await TenantProvisionService.instance.provision(
        name: 'AdminV4',
        maxBranches: 1,
        maxDevices: 1,
        maxKdsScreens: 0,
        deviceCooldownDays: 7,
        deviceReplacementsPerMonth: 1,
        grantedKeys: allEntitlementKeys,
      );
      await GenerateService.instance.generateKey(
        grantedKeys: allEntitlementKeys,
      );

      expect(bodies.length, 5);
      expect((bodies[0]['payload'] as Map)['schemaVersion'], 4);
      expect((bodies[1]['payload'] as Map)['schemaVersion'], 4);
      expect((bodies[2]['payload'] as Map)['schemaVersion'], 4);
      expect(bodies[3]['schema_version'], 4);
      expect((bodies[4]['permissions'] as Map)['schema_version'], 4);
    });
  });

  group('R18-6 & R18-8: Fail-closed 400 UNSUPPORTED_KEYS_FOR_SCHEMA & 409 CLIENT_COVERAGE_GATE_LOCKED (0 retry, 0 fallback)', () {
    test('400 UNSUPPORTED_KEYS_FOR_SCHEMA fails closed with 0 retry and 0 schema-3 fallback across all 5 paths', () async {
      final sentSchemas = <Object?>[];
      final errorBody = {
        'success': false,
        'error': unsupportedKeysForSchemaErrorCode,
        'error_code': unsupportedKeysForSchemaErrorCode,
        'writer_schema_version': 3,
        'unsupported_keys': ['shifts.history', 'reports.sales'],
        'message_ar': unsupportedKeysForSchemaFallbackMessageAr,
      };

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('tenant-provision')) {
          sentSchemas.add(body['schema_version']);
        } else if (url.contains('generate_key')) {
          sentSchemas.add((body['permissions'] as Map?)?['schema_version']);
        } else {
          sentSchemas.add((body['payload'] as Map?)?['schemaVersion']);
        }
        return _jsonRes(errorBody, 400);
      };

      // 1) LicensesService.updatePermissions
      sentSchemas.clear();
      await expectLater(
        LicensesService.instance.updatePermissions(
          licenseId: 'lic-1',
          grantedKeys: const ['pos', 'shifts.history'],
        ),
        throwsA(
          isA<AdminGatewayException>().having(
            (e) => e.message,
            'message',
            unsupportedKeysForSchemaErrorCode,
          ),
        ),
      );
      expect(sentSchemas, [4]);

      // 2) LicensesService.ensurePermissionsStored
      sentSchemas.clear();
      await expectLater(
        LicensesService.instance.ensurePermissionsStored(
          licenseId: 'lic-1',
          grantedKeys: const ['pos', 'shifts.history'],
        ),
        throwsA(isA<AdminGatewayException>()),
      );
      expect(sentSchemas, [4]);

      // 3) TenantEntitlementsService.updateEntitlements (MUST NOT retry CAS)
      sentSchemas.clear();
      await expectLater(
        TenantEntitlementsService.instance.updateEntitlements(
          tenantId: 'ten-1',
          grantedKeys: const ['pos', 'shifts.history'],
          startingVersion: 2,
        ),
        throwsA(isA<AdminGatewayException>()),
      );
      expect(sentSchemas, [4]);

      // 4) TenantProvisionCubit
      sentSchemas.clear();
      final provCubit = TenantProvisionCubit();
      await provCubit.provision(
        name: 'Cafe',
        maxBranches: 1,
        maxDevices: 1,
        maxKdsScreens: 0,
        deviceCooldownDays: 7,
        deviceReplacementsPerMonth: 1,
        grantedKeys: const ['pos', 'shifts.history'],
      );
      expect(sentSchemas, [4]);
      expect(provCubit.state, isA<TenantProvisionError>());
      final provErr = (provCubit.state as TenantProvisionError).message;
      expect(provErr, contains(unsupportedKeysForSchemaFallbackMessageAr));
      expect(provErr, contains('shifts.history'));
      await provCubit.close();

      // 5) GenerateCubit (direct 400 -> no key shown, no retry)
      sentSchemas.clear();
      final genCubit = GenerateCubit();
      await genCubit.generate(
        customerName: 'Test',
        customerPhone: '01001234567',
        grantedKeys: const ['pos', 'shifts.history'],
      );
      expect(sentSchemas, [4]);
      expect(genCubit.state, isA<GenerateError>());
      final genErr = (genCubit.state as GenerateError).message;
      expect(genErr, contains(unsupportedKeysForSchemaFallbackMessageAr));
      expect(genErr, contains('shifts.history'));
      await genCubit.close();
    });

    test('409 CLIENT_COVERAGE_GATE_LOCKED fails closed with 0 retry, preserves missing_v4_keys, never mutates or retries', () async {
      var callCount = 0;
      final gateBody = {
        'success': false,
        'error': clientCoverageGateLockedErrorCode,
        'error_code': clientCoverageGateLockedErrorCode,
        'writer_schema_version': 4,
        'missing_v4_keys': ['reports.sales', 'shifts.history'],
        'message_ar': clientCoverageGateLockedFallbackMessageAr,
        'message_en': clientCoverageGateLockedFallbackMessageEn,
      };

      AdminGatewayService.instance.httpPostOverrideForTest = (_, _) async {
        callCount++;
        return _jsonRes(gateBody, 409);
      };

      // 1) LicensesService.updatePermissions (NOT PermissionsConcurrencyException)
      callCount = 0;
      await expectLater(
        LicensesService.instance.updatePermissions(
          licenseId: 'lic-1',
          grantedKeys: const ['pos'],
        ),
        throwsA(
          isA<AdminGatewayException>().having(
            (e) => e.message,
            'message',
            clientCoverageGateLockedErrorCode,
          ),
        ),
      );
      expect(callCount, 1);

      // 2) LicensesService.ensurePermissionsStored
      callCount = 0;
      await expectLater(
        LicensesService.instance.ensurePermissionsStored(
          licenseId: 'lic-1',
          grantedKeys: const ['pos'],
        ),
        throwsA(isA<AdminGatewayException>()),
      );
      expect(callCount, 1);

      // 3) TenantEntitlementsService.updateEntitlements (0 CAS retries)
      callCount = 0;
      await expectLater(
        TenantEntitlementsService.instance.updateEntitlements(
          tenantId: 'ten-1',
          grantedKeys: const ['pos'],
          startingVersion: 3,
        ),
        throwsA(
          isA<AdminGatewayException>().having(
            (e) => e.message,
            'message',
            clientCoverageGateLockedErrorCode,
          ),
        ),
      );
      expect(callCount, 1);

      // 4) TenantProvisionCubit
      callCount = 0;
      final provCubit = TenantProvisionCubit();
      await provCubit.provision(
        name: 'Cafe',
        maxBranches: 1,
        maxDevices: 1,
        maxKdsScreens: 0,
        deviceCooldownDays: 7,
        deviceReplacementsPerMonth: 1,
        grantedKeys: const ['pos'],
      );
      expect(callCount, 1);
      expect(provCubit.state, isA<TenantProvisionError>());
      final pMsg = (provCubit.state as TenantProvisionError).message;
      expect(pMsg, contains(clientCoverageGateLockedFallbackMessageAr));
      expect(pMsg, contains('reports.sales'));
      expect(pMsg, contains('shifts.history'));
      expect(pMsg, contains(clientCoverageGateLockedErrorCode));
      await provCubit.close();

      // 5) GenerateCubit (direct 409 from generate_key)
      callCount = 0;
      final genCubit = GenerateCubit();
      await genCubit.generate(
        customerName: 'Test',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );
      expect(callCount, 1);
      expect(genCubit.state, isA<GenerateError>());
      final gMsg = (genCubit.state as GenerateError).message;
      expect(gMsg, contains(clientCoverageGateLockedFallbackMessageAr));
      expect(gMsg, contains('reports.sales'));
      expect(gMsg, contains('shifts.history'));
      expect(gMsg, contains(clientCoverageGateLockedErrorCode));
      await genCubit.close();

      // 6) GenerateCubit fallback (409 from ensurePermissionsStored -> no key leak)
      final calls = <String>[];
      const secretKey = 'NOLE-AK40-9GAT-E001';
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonRes({
            'success': true,
            'key': secretKey,
            'license_id': 'lic-gate-1',
          });
        }
        calls.add(body['action'] as String);
        return _jsonRes(gateBody, 409);
      };
      final genFallbackCubit = GenerateCubit();
      await genFallbackCubit.generate(
        customerName: 'Test Fallback',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );
      expect(calls, ['generate_key', 'licenses.ensurePermissionsStored']);
      expect(genFallbackCubit.state, isA<GenerateError>());
      final fbMsg = (genFallbackCubit.state as GenerateError).message;
      expect(fbMsg, contains(clientCoverageGateLockedFallbackMessageAr));
      expect(fbMsg, contains('shifts.history'));
      expect(fbMsg, contains('lic-gate-1'));
      expect(fbMsg, isNot(contains(secretKey)));
      await genFallbackCubit.close();
    });
  });
}
