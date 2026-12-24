import 'dart:convert';

import 'package:eldaleel_admin/core/constants/entitlement_keys.dart';
import 'package:eldaleel_admin/core/models/license_model.dart';
import 'package:eldaleel_admin/core/models/tenant_model.dart';
import 'package:eldaleel_admin/core/services/admin_gateway_service.dart';
import 'package:eldaleel_admin/features/generate/data/generate_service.dart';
import 'package:eldaleel_admin/features/licenses/data/licenses_service.dart';
import 'package:eldaleel_admin/features/licenses/presentation/widgets/entitlement_editor_dialog.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_entitlements_service.dart';
import 'package:eldaleel_admin/features/tenants/data/tenant_provision_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  tearDown(() {
    AdminGatewayService.instance.httpPostOverrideForTest = null;
  });

  group('D3-C03 (Dashboard): Catalog v4, effectiveGrantedKeys & 5-state classifier', () {
    test('catalog has 38 keys matching POS order with 14 v4 keys after employees.attendance', () {
      expect(entitlementSchemaVersion, 4);
      expect(allEntitlementKeys, const <String>[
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
        'settings.restaurant',
        'settings.employees',
        'settings.financial',
        'settings.permissions',
        'settings.system',
        'settings.inventory',
        'settings.suppliers',
        'settings.fingerprint',
        'settings.branches',
        'reports.employee',
        'reports.expenses',
        'kds',
        'employees.attendance',
        'reports.sales',
        'reports.inventory',
        'reports.customers',
        'reports.financial_center',
        'reports.suppliers',
        'reports.kitchen',
        'reports.menu',
        'employees.leaves_advances',
        'offers.analytics',
        'offers.competitions',
        'inventory.purchase_orders',
        'inventory.stocktake',
        'inventory.transfers',
        'shifts.history',
      ]);
      expect(attendanceSinceSchemaVersion, 3);
      expect(v4SinceSchemaVersion, 4);
      expect(entitlementKeyDescriptionAttendance, isNotEmpty);
      expect(entitlementKeyDescriptionAttendanceEn, isNotEmpty);
    });

    test('effectiveGrantedKeys handles schema 1/2/3/4/absent x empty/non-empty + dedupe order', () {
      final v4Tail = allEntitlementKeys.sublist(24);
      // Empty stays empty across all schemas
      for (final s in [1, 2, 3, 4]) {
        expect(effectiveGrantedKeysForSchema(s, const []), isEmpty);
        expect(
          effectiveGrantedKeys({'schema_version': s, 'granted_keys': []}),
          isEmpty,
        );
      }

      // Schema 1 (or absent) non-empty appends kds, employees.attendance, and 14 v4 keys
      expect(
        effectiveGrantedKeysForSchema(1, const ['pos', 'pos', 'employees']),
        ['pos', 'employees', 'kds', 'employees.attendance', ...v4Tail],
      );
      expect(
        effectiveGrantedKeys(const {'granted_keys': ['pos']}),
        ['pos', 'kds', 'employees.attendance', ...v4Tail],
      );

      // Schema 2 non-empty appends employees.attendance + 14 v4 keys
      expect(
        effectiveGrantedKeysForSchema(2, const ['pos', 'kds']),
        ['pos', 'kds', 'employees.attendance', ...v4Tail],
      );

      // Schema 3 non-empty appends 14 v4 keys only
      expect(
        effectiveGrantedKeysForSchema(3, const ['pos', 'employees']),
        ['pos', 'employees', ...v4Tail],
      );

      // Schema 4 non-empty makes NO additions
      expect(
        effectiveGrantedKeysForSchema(4, const ['pos', 'employees']),
        const ['pos', 'employees'],
      );
    });

    test('MalformedExplicitBlock NEVER becomes FullGrant across all corrupt shapes', () {
      final malformedCases = <String, ({Object? block, int version})>{
        'v>0 with null block': (block: null, version: 2),
        'non-Map block (string)': (block: 'corrupt', version: 1),
        'non-Map block (list)': (block: const ['pos'], version: 0),
        'granted_keys null': (
          block: const {'schema_version': 2, 'granted_keys': null},
          version: 1,
        ),
        'granted_keys not a List': (
          block: const {'schema_version': 2, 'granted_keys': 'pos'},
          version: 1,
        ),
        'granted_keys contains non-String': (
          block: const {'schema_version': 3, 'granted_keys': ['pos', 42]},
          version: 1,
        ),
        'schema_version = 0': (
          block: const {'schema_version': 0, 'granted_keys': ['pos']},
          version: 1,
        ),
        'schema_version = 5 (future)': (
          block: const {'schema_version': 5, 'granted_keys': ['pos']},
          version: 1,
        ),
        'schema_version non-int': (
          block: const {'schema_version': '3', 'granted_keys': ['pos']},
          version: 1,
        ),
        'unknown entitlement key': (
          block: const {
            'schema_version': 3,
            'granted_keys': ['pos', 'unknown.key'],
          },
          version: 1,
        ),
        'negative db version': (
          block: null,
          version: -1,
        ),
      };

      for (final entry in malformedCases.entries) {
        final c = classifyStoredEntitlementBlock(
          entry.value.block,
          entry.value.version,
        );
        expect(
          c.kind,
          StoredEntitlementBlockKind.malformedExplicitBlock,
          reason: 'Case failed: ${entry.key}',
        );
        expect(c.effectiveKeys, isEmpty, reason: 'Case leaked keys: ${entry.key}');
        expect(c.isEligibleLegacyMissing, isFalse);
      }

      final unknown = classifyStoredEntitlementBlock(
        const {
          'schema_version': 3,
          'granted_keys': ['pos', 'foo.bar'],
        },
        3,
      );
      expect(unknown.invalidKeys, const ['foo.bar']);
    });

    test('LicenseModel and TenantModel preserve raw corrupt blocks and never treat them as legacy', () {
      final license = LicenseModel.fromJson({
        'id': 'lic-1',
        'key_hash': 'hash',
        'status': 'ACTIVE',
        'activation_attempts': 0,
        'created_at': '2026-01-01T00:00:00Z',
        'permissions': 'not-a-map',
        'permissions_version': 2,
      });
      expect(license.isMalformedPermissions, isTrue);
      expect(license.isLegacyPermissions, isFalse);
      expect(license.grantedKeys, isEmpty);

      final tenant = TenantModel.fromJson({
        'id': 'ten-1',
        'name': 'Test Tenant',
        'status': 'ACTIVE',
        'entitlements': {'schema_version': 2, 'granted_keys': [123]},
        'entitlements_version': 4,
      });
      expect(tenant.isMalformedEntitlements, isTrue);
      expect(tenant.isOpenByDefault, isFalse);
      expect(tenant.grantedKeys, isEmpty);
    });
  });

  group('D3-C07: EntitlementEditorDialog 5 states', () {
    Future<void> pumpDialog(
      WidgetTester tester, {
      required EntitlementEditorKind kind,
      required StoredEntitlementClassification classification,
      ValueChanged<Set<String>?>? onResult,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  final res = await showDialog<Set<String>>(
                    context: context,
                    builder: (_) => EntitlementEditorDialog(
                      kind: kind,
                      currentVersion: classification.currentVersion,
                      currentGrantedKeys: classification.effectiveKeys,
                      classification: classification,
                    ),
                  );
                  onResult?.call(res);
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
    }

    testWidgets('eligibleLegacyMissingBlock prefills 38 keys + legacy banner', (tester) async {
      Set<String>? saved;
      final cls = classifyStoredEntitlementBlock(null, 0);
      await pumpDialog(
        tester,
        kind: EntitlementEditorKind.legacyLicense,
        classification: cls,
        onResult: (r) => saved = r,
      );

      expect(find.textContaining('ترخيص قديم مفتوح بالكامل'), findsOneWidget);
      expect(find.textContaining('schema: 1 → 4'), findsOneWidget);
      expect(find.textContaining('version: 0 → 1'), findsOneWidget);
      expect(find.textContaining('(38/38)'), findsOneWidget);

      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved?.length, 38);
    });

    testWidgets('malformedExplicitBlock disables editing & Save and shows diagnostic reason + unknown keys', (tester) async {
      final cls = classifyStoredEntitlementBlock(
        const {
          'schema_version': 4,
          'granted_keys': ['pos', 'mystery.feature'],
        },
        5,
      );
      await pumpDialog(
        tester,
        kind: EntitlementEditorKind.tenant,
        classification: cls,
      );

      expect(find.textContaining('بيانات غير صالحة: UNKNOWN_ENTITLEMENT_KEYS'), findsOneWidget);
      expect(find.textContaining('mystery.feature'), findsOneWidget);
      expect(find.textContaining('(0/38)'), findsOneWidget);
      expect(find.textContaining('schema: غير صالحة'), findsOneWidget);

      final saveBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'حفظ'),
      );
      expect(saveBtn.onPressed, isNull);
    });

    testWidgets('validLegacySchemaBlock (v2, version > 0) shows pinning banner and checks attendance + 14 v4 keys', (tester) async {
      Set<String>? saved;
      final cls = classifyStoredEntitlementBlock(
        const {
          'schema_version': 2,
          'granted_keys': ['pos', 'employees', 'kds'],
        },
        5,
      );
      await pumpDialog(
        tester,
        kind: EntitlementEditorKind.tenant,
        classification: cls,
        onResult: (r) => saved = r,
      );

      expect(
        find.textContaining('سيتم تثبيت schema 4 عند الحفظ'),
        findsOneWidget,
      );
      expect(find.textContaining('مفتوح بالكامل'), findsNothing);
      expect(find.textContaining('schema: 2 → 4'), findsOneWidget);
      expect(find.textContaining('version: 5 → 6'), findsOneWidget);
      expect(find.textContaining('(18/38)'), findsOneWidget);

      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved, contains(attendanceEntitlementKey));
      expect(saved, contains(kdsEntitlementKey));
      expect(saved, contains(shiftsHistoryEntitlementKey));
    });

    testWidgets('validExplicitEmptyBlock keeps empty selection + full-denial banner', (tester) async {
      final cls = classifyStoredEntitlementBlock(
        const {'schema_version': 4, 'granted_keys': []},
        3,
      );
      await pumpDialog(
        tester,
        kind: EntitlementEditorKind.legacyLicense,
        classification: cls,
      );

      expect(find.textContaining('رفض كامل'), findsOneWidget);
      expect(find.textContaining('(0/38)'), findsOneWidget);
    });

    testWidgets('validCurrentSchemaBlock (v4) preserves explicit omission of attendance and v4 keys', (tester) async {
      Set<String>? saved;
      final cls = classifyStoredEntitlementBlock(
        const {
          'schema_version': 4,
          'granted_keys': ['pos', 'employees'],
        },
        7,
      );
      await pumpDialog(
        tester,
        kind: EntitlementEditorKind.tenant,
        classification: cls,
        onResult: (r) => saved = r,
      );

      expect(find.textContaining('(2/38)'), findsOneWidget);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved, {'pos', 'employees'});
      expect(saved, isNot(contains(attendanceEntitlementKey)));
    });
  });

  group('D3-C07: Services schema 4 writes, 409 SCHEMA_DOWNGRADE_REJECTED (0 retry), & CAS', () {
    test('all 5 write paths send schema 4 matching Edge Function field names', () async {
      final calls = <({String url, Map<String, dynamic> body})>[];
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        calls.add((url: url, body: body));
        if (url.contains('tenant-provision')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'tenant_id': 't-1',
              'activation_code': 'ACT-1',
              'name': 'Cafe',
              'max_branches': 1,
              'max_devices': 1,
              'device_cooldown_days': 7,
              'device_replacements_per_month': 1,
              'entitlements_version': 1,
            }),
            200,
          );
        }
        if (url.contains('generate_key')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'key': 'KEY-1',
              'license_id': 'l-1',
            }),
            200,
          );
        }
        final action = body['action'];
        if (action == 'entitlements.update') {
          return http.Response(
            jsonEncode({'success': true, 'entitlements_version': 2}),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'permissionsVersion': 2},
          }),
          200,
        );
      };

      await LicensesService.instance.updatePermissions(
        licenseId: 'lic-1',
        grantedKeys: const ['pos'],
      );
      await LicensesService.instance.ensurePermissionsStored(
        licenseId: 'lic-1',
        grantedKeys: const ['pos'],
      );
      await TenantEntitlementsService.instance.updateEntitlements(
        tenantId: 'ten-1',
        grantedKeys: const ['pos'],
        startingVersion: 1,
      );
      await TenantProvisionService.instance.provision(
        name: 'Cafe',
        maxBranches: 1,
        maxDevices: 1,
        maxKdsScreens: 0,
        deviceCooldownDays: 7,
        deviceReplacementsPerMonth: 1,
        grantedKeys: const ['pos'],
      );
      await GenerateService.instance.generateKey(grantedKeys: const ['pos']);

      expect(calls.length, 5);
      // admin-gateway uses camelCase `schemaVersion`
      expect((calls[0].body['payload'] as Map)['schemaVersion'], 4);
      expect((calls[1].body['payload'] as Map)['schemaVersion'], 4);
      expect((calls[2].body['payload'] as Map)['schemaVersion'], 4);
      // tenant-provision uses snake_case `schema_version`
      expect(calls[3].body['schema_version'], 4);
      // generate_key uses `permissions.schema_version`
      expect((calls[4].body['permissions'] as Map)['schema_version'], 4);
    });

    test('409 SCHEMA_DOWNGRADE_REJECTED throws SchemaDowngradeRejectedException with ZERO retry', () async {
      var callCount = 0;
      AdminGatewayService.instance.httpPostOverrideForTest = (_, _) async {
        callCount++;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'success': false,
              'error': 'SCHEMA_DOWNGRADE_REJECTED',
              'error_code': 'SCHEMA_DOWNGRADE_REJECTED',
              'stored_schema_version': 4,
              'writer_schema_version': 3,
              'message_ar': 'إصدار أقدم من المخزّن',
              'message_en': 'Older than stored schema',
            }),
          ),
          409,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      };

      // 1) Tenant entitlements.update — MUST NOT retry inside CAS loop
      try {
        await TenantEntitlementsService.instance.updateEntitlements(
          tenantId: 'ten-1',
          grantedKeys: const ['pos'],
          startingVersion: 5,
        );
        fail('Expected SchemaDowngradeRejectedException');
      } on SchemaDowngradeRejectedException catch (e) {
        expect(e.storedSchemaVersion, 4);
        expect(e.writerSchemaVersion, 3);
        expect(e.messageAr, 'إصدار أقدم من المخزّن');
        expect(e.messageEn, 'Older than stored schema');
      }
      expect(callCount, 1);

      // 2) Licenses updatePermissions — MUST NOT retry
      callCount = 0;
      await expectLater(
        LicensesService.instance.updatePermissions(
          licenseId: 'lic-1',
          grantedKeys: const ['pos'],
        ),
        throwsA(isA<SchemaDowngradeRejectedException>()),
      );
      expect(callCount, 1);

      // 3) Licenses ensurePermissionsStored — MUST NOT retry
      callCount = 0;
      await expectLater(
        LicensesService.instance.ensurePermissionsStored(
          licenseId: 'lic-1',
          grantedKeys: const ['pos'],
        ),
        throwsA(isA<SchemaDowngradeRejectedException>()),
      );
      expect(callCount, 1);
    });

    test('CAS retry on VERSION_CONFLICT and PermissionsConcurrencyException on PERMISSIONS_CONFLICT remain intact', () async {
      var attempts = 0;
      AdminGatewayService.instance.httpPostOverrideForTest = (_, body) async {
        attempts++;
        if (attempts == 1) {
          return http.Response(
            jsonEncode({
              'success': false,
              'error': 'VERSION_CONFLICT',
              'current_version': 8,
            }),
            409,
          );
        }
        expect((body['payload'] as Map)['expectedVersion'], 8);
        return http.Response(
          jsonEncode({'success': true, 'entitlements_version': 9}),
          200,
        );
      };

      final newVer = await TenantEntitlementsService.instance.updateEntitlements(
        tenantId: 'ten-1',
        grantedKeys: const ['pos'],
        startingVersion: 7,
      );
      expect(newVer, 9);
      expect(attempts, 2);

      AdminGatewayService.instance.httpPostOverrideForTest = (_, _) async {
        return http.Response(
          jsonEncode({'success': false, 'error': 'PERMISSIONS_CONFLICT'}),
          409,
        );
      };
      await expectLater(
        LicensesService.instance.updatePermissions(
          licenseId: 'lic-1',
          grantedKeys: const ['pos'],
        ),
        throwsA(isA<PermissionsConcurrencyException>()),
      );
    });

    testWidgets('UI SnackBar renders SchemaDowngradeRejectedException Arabic message + refresh row action', (tester) async {
      var refreshed = false;
      const err = SchemaDowngradeRejectedException(
        storedSchemaVersion: 4,
        writerSchemaVersion: 3,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err.messageAr),
                        action: SnackBarAction(
                          label: 'تحديث الصف',
                          onPressed: () => refreshed = true,
                        ),
                      ),
                    );
                  },
                  child: const Text('TRIGGER'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('TRIGGER'));
      await tester.pumpAndSettle();
      expect(find.text(schemaDowngradeFallbackMessageAr), findsOneWidget);
      expect(find.text('تحديث الصف'), findsOneWidget);
      await tester.tap(find.text('تحديث الصف'));
      await tester.pump();
      expect(refreshed, isTrue);
    });
  });
}
