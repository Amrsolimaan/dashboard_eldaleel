import 'dart:convert';

import 'package:eldaleel_admin/core/constants/entitlement_keys.dart';
import 'package:eldaleel_admin/core/services/admin_gateway_service.dart';
import 'package:eldaleel_admin/features/generate/data/generate_service.dart';
import 'package:eldaleel_admin/features/generate/presentation/cubit/generate_cubit.dart';
import 'package:eldaleel_admin/features/generate/presentation/cubit/generate_state.dart';
import 'package:eldaleel_admin/features/generate/presentation/screens/generate_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

Map<String, dynamic> _licenseRowJson({
  required String id,
  required Object? permissions,
  required int permissionsVersion,
}) {
  return {
    'id': id,
    'key_hash': 'hash-$id',
    'status': 'UNUSED',
    'activation_attempts': 0,
    'created_at': '2026-12-19T00:00:00.000Z',
    'permissions': permissions,
    'permissions_version': permissionsVersion,
  };
}

http.Response _jsonResponse(Map<String, dynamic> body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  tearDown(() {
    AdminGatewayService.instance.httpPostOverrideForTest = null;
  });

  group('matchesExpectedPermissionsBlock', () {
    test('accepts exact schema 3 match including empty denial and dedupe/sort', () {
      expect(
        matchesExpectedPermissionsBlock(
          rawPermissions: {
            'schema_version': 3,
            'version': 1,
            'granted_keys': ['reports.employee', 'pos', 'employees'],
          },
          permissionsVersion: 1,
          expectedKeys: ['employees', 'pos', 'reports.employee'],
        ),
        isTrue,
      );
      expect(
        matchesExpectedPermissionsBlock(
          rawPermissions: {
            'schema_version': 3,
            'version': 1,
            'granted_keys': <String>[],
          },
          permissionsVersion: 1,
          expectedKeys: const [],
        ),
        isTrue,
      );
      expect(
        matchesExpectedPermissionsBlock(
          rawPermissions: {
            'schema_version': 3,
            'granted_keys': ['pos'],
          },
          permissionsVersion: 2,
          expectedKeys: const ['pos'],
        ),
        isTrue,
      );
    });

    test('rejects null, non-Map, version < 1, wrong schema, mismatched version, and key drift', () {
      final invalidCases = <String, bool>{
        'null permissions': matchesExpectedPermissionsBlock(
          rawPermissions: null,
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'non-map permissions': matchesExpectedPermissionsBlock(
          rawPermissions: 'corrupt',
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'permissionsVersion null': matchesExpectedPermissionsBlock(
          rawPermissions: const {'schema_version': 3, 'granted_keys': ['pos']},
          permissionsVersion: null,
          expectedKeys: const ['pos'],
        ),
        'permissionsVersion 0': matchesExpectedPermissionsBlock(
          rawPermissions: const {'schema_version': 3, 'granted_keys': ['pos']},
          permissionsVersion: 0,
          expectedKeys: const ['pos'],
        ),
        'schema 2 instead of 3': matchesExpectedPermissionsBlock(
          rawPermissions: const {'schema_version': 2, 'granted_keys': ['pos']},
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'block version mismatch': matchesExpectedPermissionsBlock(
          rawPermissions: const {
            'schema_version': 3,
            'version': 2,
            'granted_keys': ['pos'],
          },
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'non-string element in granted_keys': matchesExpectedPermissionsBlock(
          rawPermissions: const {
            'schema_version': 3,
            'granted_keys': ['pos', 123],
          },
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'extra key (employees.attendance leaked)': matchesExpectedPermissionsBlock(
          rawPermissions: const {
            'schema_version': 3,
            'granted_keys': ['pos', 'employees.attendance'],
          },
          permissionsVersion: 1,
          expectedKeys: const ['pos'],
        ),
        'missing key': matchesExpectedPermissionsBlock(
          rawPermissions: const {
            'schema_version': 3,
            'granted_keys': ['pos'],
          },
          permissionsVersion: 1,
          expectedKeys: const ['pos', 'employees'],
        ),
      };

      for (final entry in invalidCases.entries) {
        expect(entry.value, isFalse, reason: entry.key);
      }
    });
  });

  group('D-G3-R1B Fail-Closed Issuance', () {
    test('V01-T10: atomic v3 issuance succeeds without calling ensurePermissionsStored or licenses.list', () async {
      final calls = <String>[];
      Map<String, dynamic>? sentGenerateBody;

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          sentGenerateBody = body;
          return _jsonResponse({
            'success': true,
            'key': 'ABCD-EFGH-IJKL-MNOP',
            'expires_at': '2027-12-19T00:00:00.000Z',
            'license_id': 'lic-atomic-1',
            'permissions': {
              'schema_version': 3,
              'version': 1,
              'granted_keys': ['employees', 'pos', 'reports.employee'],
            },
            'permissions_version': 1,
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({'success': false, 'error': 'UNEXPECTED_CALL'}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'مطعم الدليل',
        customerPhone: '01001234567',
        grantedKeys: const ['reports.employee', 'pos', 'employees'],
      );

      expect(calls, ['generate_key']);
      expect(sentGenerateBody?['permissions'], {
        'schema_version': 3,
        'granted_keys': ['employees', 'pos', 'reports.employee'],
      });
      expect(
        (sentGenerateBody?['permissions'] as Map)['granted_keys'],
        isNot(contains(attendanceEntitlementKey)),
      );
      expect(cubit.state, isA<GenerateSuccess>());
      final ok = cubit.state as GenerateSuccess;
      expect(ok.key, 'ABCD-EFGH-IJKL-MNOP');
      expect(ok.licenseId, 'lic-atomic-1');
      expect(ok.permissionsWarning, isNull);
      await cubit.close();
    });

    test('V01-T10: atomic explicit empty denial (granted_keys: []) succeeds with zero fallback calls', () async {
      final calls = <String>[];
      Map<String, dynamic>? sentGenerateBody;

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          sentGenerateBody = body;
          return _jsonResponse({
            'success': true,
            'key': 'ZERO-KEYS-0001-AAAA',
            'expires_at': null,
            'license_id': 'lic-empty-1',
            'permissions': {
              'schema_version': 3,
              'version': 1,
              'granted_keys': <String>[],
            },
            'permissions_version': 1,
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({'success': false, 'error': 'UNEXPECTED_CALL'}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Blocked',
        customerPhone: '01001234567',
        grantedKeys: const [],
      );

      expect(calls, ['generate_key']);
      expect(sentGenerateBody?['permissions'], {
        'schema_version': 3,
        'granted_keys': <String>[],
      });
      expect(cubit.state, isA<GenerateSuccess>());
      final ok = cubit.state as GenerateSuccess;
      expect(ok.key, 'ZERO-KEYS-0001-AAAA');
      expect(ok.licenseId, 'lic-empty-1');
      expect(ok.permissionsWarning, isNull);
      await cubit.close();
    });

    test('V01-T10: atomic replacement issuance preserves replacement warning', () async {
      final calls = <String>[];
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          expect(body['replacesLicenseId'], 'old-revoked-id');
          return _jsonResponse({
            'success': true,
            'key': 'REPL-0001-0002-0003',
            'expires_at': null,
            'license_id': 'new-lic-id',
            'replaces_license_id': 'old-revoked-id',
            'warnings': ['CUSTOMER_NAME_DIFFERS'],
            'permissions': {
              'schema_version': 3,
              'version': 1,
              'granted_keys': ['pos'],
            },
            'permissions_version': 1,
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({'success': false}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'اسم جديد',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
        replacesLicenseId: 'old-revoked-id',
      );

      expect(calls, ['generate_key']);
      expect(cubit.state, isA<GenerateSuccess>());
      final ok = cubit.state as GenerateSuccess;
      expect(ok.key, 'REPL-0001-0002-0003');
      expect(ok.licenseId, 'new-lic-id');
      expect(ok.replacementWarning, contains('الاسم'));
      await cubit.close();
    });

    test('V01-T08: missing or blank license_id with explicit permissions fails closed with no retry or key leak', () async {
      for (final badLicenseId in [null, '', '   ']) {
        final calls = <String>[];
        const secretKey = 'SECR-ETKY-NOLE-AK01';

        AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
          if (url.contains('generate_key')) {
            calls.add('generate_key');
            return _jsonResponse({
              'success': true,
              'key': secretKey,
              'expires_at': null,
              if (badLicenseId != null) 'license_id': badLicenseId,
              'permissions': {
                'schema_version': 3,
                'version': 1,
                'granted_keys': ['pos'],
              },
              'permissions_version': 1,
            });
          }
          calls.add(body['action'] as String);
          return _jsonResponse({'success': true});
        };

        final cubit = GenerateCubit();
        await cubit.generate(
          customerName: 'No License ID',
          customerPhone: '01001234567',
          grantedKeys: const ['pos'],
        );

        expect(calls, ['generate_key'], reason: 'no fallback or retry for $badLicenseId');
        expect(cubit.state, isA<GenerateError>());
        final err = cubit.state as GenerateError;
        expect(err.message, isNot(contains(secretKey)));
        expect(err.message, contains('معرّف الترخيص'));
        await cubit.close();
      }
    });

    test('V01-T07: ensurePermissionsStored HTTP error fails closed with no GenerateSuccess, no key leak, and no retry', () async {
      final calls = <String>[];
      const secretKey = 'SECR-ETKY-ERR5-0001';

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': secretKey,
            'expires_at': null,
            'license_id': 'lic-fail-500',
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({'success': false, 'error': 'SERVER_ERROR'}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Fail Save',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );

      expect(calls, ['generate_key', 'licenses.ensurePermissionsStored']);
      expect(cubit.state, isA<GenerateError>());
      final err = cubit.state as GenerateError;
      expect(err.message, contains('lic-fail-500'));
      expect(err.message, isNot(contains(secretKey)));
      await cubit.close();
    });

    test('V01-T07: ensurePermissionsStored 409 SCHEMA_DOWNGRADE_REJECTED fails closed with zero retry', () async {
      final calls = <String>[];
      const secretKey = 'SECR-ETKY-409D-0001';

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': secretKey,
            'expires_at': null,
            'license_id': 'lic-downgrade-1',
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse(
          {
            'success': false,
            'error': 'SCHEMA_DOWNGRADE_REJECTED',
            'error_code': 'SCHEMA_DOWNGRADE_REJECTED',
            'stored_schema_version': 4,
            'writer_schema_version': 3,
            'message_ar': 'إصدار أقدم من المخزّن',
            'message_en': 'Older than stored',
          },
          409,
        );
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Downgrade',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );

      expect(calls, ['generate_key', 'licenses.ensurePermissionsStored']);
      expect(cubit.state, isA<GenerateError>());
      final err = cubit.state as GenerateError;
      expect(err.message, contains('إصدار أقدم من المخزّن'));
      expect(err.message, contains('lic-downgrade-1'));
      expect(err.message, isNot(contains(secretKey)));
      await cubit.close();
    });

    test('V01-T07: ensurePermissionsStored HTTP 200 stored:true with mismatched inline block fails closed', () async {
      final calls = <String>[];
      const secretKey = 'SECR-ETKY-MISM-ATCH';

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': secretKey,
            'expires_at': null,
            'license_id': 'lic-mismatch-inline',
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({
          'success': true,
          'data': {
            'stored': true,
            'changed': true,
            'permissionsVersion': 1,
            'permissions': {
              'schema_version': 3,
              'version': 1,
              // Unrequested `employees.attendance` leaked!
              'granted_keys': ['pos', 'employees.attendance'],
            },
          },
        });
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Mismatch Inline',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );

      expect(calls, ['generate_key', 'licenses.ensurePermissionsStored']);
      expect(cubit.state, isA<GenerateError>());
      final err = cubit.state as GenerateError;
      expect(err.message, contains('لا تطابق الصلاحيات المطلوبة'));
      expect(err.message, contains('lic-mismatch-inline'));
      expect(err.message, isNot(contains(secretKey)));
      await cubit.close();
    });

    test('V01-T07: ensurePermissionsStored stored:true without block + mismatched re-read fails closed', () async {
      final calls = <String>[];
      const secretKey = 'SECR-ETKY-RERE-AD01';

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': secretKey,
            'expires_at': null,
            'license_id': 'lic-mismatch-reread',
            // Server returned schema 2 (not confirmed at schema 3) -> triggers fallback check.
            'permissions': {
              'schema_version': 2,
              'version': 1,
              'granted_keys': ['pos'],
            },
            'permissions_version': 1,
          });
        }
        final action = body['action'] as String;
        calls.add(action);
        if (action == 'licenses.ensurePermissionsStored') {
          return _jsonResponse({
            'success': true,
            'data': {
              'stored': true,
              'changed': false,
              'permissionsVersion': 1,
            },
          });
        }
        if (action == 'licenses.list') {
          return _jsonResponse({
            'success': true,
            'data': [
              _licenseRowJson(
                id: 'lic-mismatch-reread',
                permissions: {
                  'schema_version': 2,
                  'version': 1,
                  'granted_keys': ['pos'],
                },
                permissionsVersion: 1,
              ),
            ],
          });
        }
        return _jsonResponse({'success': false}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Mismatch Re-read',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );

      expect(calls, [
        'generate_key',
        'licenses.ensurePermissionsStored',
        'licenses.list',
      ]);
      expect(cubit.state, isA<GenerateError>());
      final err = cubit.state as GenerateError;
      expect(err.message, contains('lic-mismatch-reread'));
      expect(err.message, isNot(contains(secretKey)));
      await cubit.close();
    });

    test('V01-T11: compatibility fallback succeeds when re-read confirms exact schema 3 block', () async {
      final calls = <String>[];

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': 'FALL-BACK-OK01-0001',
            'expires_at': null,
            'license_id': 'lic-fallback-ok',
          });
        }
        final action = body['action'] as String;
        calls.add(action);
        if (action == 'licenses.ensurePermissionsStored') {
          return _jsonResponse({
            'success': true,
            'data': {
              'stored': true,
              'changed': true,
              'permissionsVersion': 1,
            },
          });
        }
        if (action == 'licenses.list') {
          return _jsonResponse({
            'success': true,
            'data': [
              _licenseRowJson(
                id: 'lic-fallback-ok',
                permissions: {
                  'schema_version': 3,
                  'version': 1,
                  'granted_keys': ['employees', 'pos'],
                },
                permissionsVersion: 1,
              ),
            ],
          });
        }
        return _jsonResponse({'success': false}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Fallback OK',
        customerPhone: '01001234567',
        grantedKeys: const ['pos', 'employees'],
      );

      expect(calls, [
        'generate_key',
        'licenses.ensurePermissionsStored',
        'licenses.list',
      ]);
      expect(cubit.state, isA<GenerateSuccess>());
      final ok = cubit.state as GenerateSuccess;
      expect(ok.key, 'FALL-BACK-OK01-0001');
      expect(ok.licenseId, 'lic-fallback-ok');
      expect(ok.permissionsWarning, isNull);
      await cubit.close();
    });

    test('V01-T11: compatibility fallback accepts inline matching block without re-reading licenses.list', () async {
      final calls = <String>[];

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          return _jsonResponse({
            'success': true,
            'key': 'INLN-BACK-OK01-0001',
            'expires_at': null,
            'license_id': 'lic-inline-ok',
          });
        }
        final action = body['action'] as String;
        calls.add(action);
        return _jsonResponse({
          'success': true,
          'data': {
            'stored': true,
            'changed': true,
            'permissionsVersion': 1,
            'permissions': {
              'schema_version': 3,
              'version': 1,
              'granted_keys': ['pos'],
            },
          },
        });
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Inline OK',
        customerPhone: '01001234567',
        grantedKeys: const ['pos'],
      );

      expect(calls, ['generate_key', 'licenses.ensurePermissionsStored']);
      expect(cubit.state, isA<GenerateSuccess>());
      await cubit.close();
    });

    test('V01-T06 (Dashboard): intentional Legacy issuance omits permissions and preserves legacy behavior', () async {
      final calls = <String>[];
      Map<String, dynamic>? sentGenerateBody;

      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          calls.add('generate_key');
          sentGenerateBody = body;
          return _jsonResponse({
            'success': true,
            'key': 'LEGC-0001-0002-0003',
            'expires_at': null,
            'license_id': 'lic-legacy-1',
            'permissions': null,
            'permissions_version': 0,
          });
        }
        calls.add(body['action'] as String);
        return _jsonResponse({'success': false}, 500);
      };

      final cubit = GenerateCubit();
      await cubit.generate(
        customerName: 'Legacy Customer',
        customerPhone: '01001234567',
        grantedKeys: null,
      );

      expect(calls, ['generate_key']);
      expect(sentGenerateBody?.containsKey('permissions'), isFalse);
      expect(cubit.state, isA<GenerateSuccess>());
      final ok = cubit.state as GenerateSuccess;
      expect(ok.key, 'LEGC-0001-0002-0003');
      expect(ok.licenseId, 'lic-legacy-1');
      await cubit.close();
    });

    testWidgets('UI: GenerateScreen never displays key, copy button, or share button on fail-closed GenerateError', (tester) async {
      const secretKey = 'UIHI-DDEN-KEY1-0001';
      AdminGatewayService.instance.httpPostOverrideForTest = (url, body) async {
        if (url.contains('generate_key')) {
          return _jsonResponse({
            'success': true,
            'key': secretKey,
            'expires_at': null,
            // Missing license_id triggers immediate Fail-Closed
          });
        }
        return _jsonResponse({'success': true, 'data': []});
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: GenerateScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'اسم العميل *'),
        'عميل اختبار',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف *'),
        '01001234567',
      );

      final genBtn = find.widgetWithText(ElevatedButton, 'توليد مفتاح جديد');
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('تم رفض عرض المفتاح'), findsOneWidget);
      expect(find.text(secretKey), findsNothing);
      expect(find.text('نسخ'), findsNothing);
      expect(find.text('مشاركة'), findsNothing);
      expect(find.text('تم توليد المفتاح بنجاح'), findsNothing);
    });
  });
}
