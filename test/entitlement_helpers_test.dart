import 'package:eldaleel_admin/core/constants/entitlement_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('catalog integrity', () {
    test('schema version is 3 (employees.attendance added, D-P3)', () {
      expect(entitlementSchemaVersion, 3);
    });

    test('catalog has exactly 24 unique keys with employees.attendance after kds', () {
      expect(allEntitlementKeys.length, 24);
      expect({...allEntitlementKeys}.length, allEntitlementKeys.length);
      final kdsIdx = allEntitlementKeys.indexOf(kdsEntitlementKey);
      expect(allEntitlementKeys[kdsIdx + 1], attendanceEntitlementKey);
    });

    test('groups partition the catalog without overlaps', () {
      final grouped = {
        ...mainEntitlementKeys,
        ...settingsEntitlementKeys,
        ...reportsEntitlementKeys,
        ...featureEntitlementKeys,
      };
      expect(grouped, allEntitlementKeys.toSet());
    });

    test('parent keys are declared', () {
      expect(settingsParentKey, 'settings');
      expect(reportsParentKey, 'reports');
    });

    test('every catalog key has an Arabic label', () {
      for (final key in allEntitlementKeys) {
        final label = entitlementKeyLabel(key);
        expect(label, isNotEmpty);
        expect(label, isNot(key));
      }
    });

    test('unknown key label falls back to raw key', () {
      expect(entitlementKeyLabel('nope'), 'nope');
    });
  });

  group('findInvalidEntitlementKeys', () {
    test('returns empty for valid keys', () {
      expect(findInvalidEntitlementKeys(['pos', 'settings.system']), isEmpty);
    });

    test('flags unknown keys and de-duplicates', () {
      expect(
        findInvalidEntitlementKeys(['pos', 'bogus', 'bogus']),
        ['bogus'],
      );
    });

    test('flags non-catalog sub-tab key', () {
      expect(
        findInvalidEntitlementKeys(['settings.nonexistent']),
        ['settings.nonexistent'],
      );
    });
  });

  group('dedupeAndSortEntitlementKeys', () {
    test('de-duplicates and sorts alphabetically', () {
      expect(
        dedupeAndSortEntitlementKeys(
          ['settings.system', 'pos', 'settings.system', 'customers'],
        ),
        ['customers', 'pos', 'settings.system'],
      );
    });

    test('empty input yields empty list', () {
      expect(dedupeAndSortEntitlementKeys([]), isEmpty);
    });
  });

  group('computeNextPermissionsVersion', () {
    test('legacy 0 becomes 1', () {
      expect(computeNextPermissionsVersion(0), 1);
    });

    test('fresh edit increments by one', () {
      expect(computeNextPermissionsVersion(1), 2);
      expect(computeNextPermissionsVersion(7), 8);
    });

    test('never returns 0 even for negative input', () {
      expect(computeNextPermissionsVersion(-3), 1);
    });
  });

  group('buildPermissionsBlock', () {
    test('writes schema, bumped version and sorted keys', () {
      final block = buildPermissionsBlock(
        grantedKeys: ['settings.system', 'pos'],
        currentVersion: 2,
      );
      expect(block['schema_version'], entitlementSchemaVersion);
      expect(block['version'], 3);
      expect(block['granted_keys'], ['pos', 'settings.system']);
    });

    test('legacy current version yields version 1', () {
      final block = buildPermissionsBlock(
        grantedKeys: ['pos'],
        currentVersion: 0,
      );
      expect(block['version'], 1);
    });
  });

  group('isLegacyPermissions', () {
    test('true strictly for eligible legacy rows (version 0, null or valid block)', () {
      expect(isLegacyPermissions(null, 0), isTrue);
      expect(isLegacyPermissions({}, 0), isFalse); // malformed missing granted_keys
      expect(
        isLegacyPermissions({'schema_version': 1, 'granted_keys': ['pos']}, 0),
        isTrue,
      );
    });

    test('false for version >= 1 including null or explicit block', () {
      expect(isLegacyPermissions(null, 1), isFalse);
      expect(
        isLegacyPermissions({'version': 1, 'granted_keys': []}, 1),
        isFalse,
      );
    });
  });

  group('unreachableChildKeys', () {
    test('flags child keys granted without their parent', () {
      final keys = {'settings.system', 'reports.employee'};
      expect(unreachableChildKeys(keys), ['settings.system', 'reports.employee']);
      expect(hasUnreachableChildKeys(keys), isTrue);
    });

    test('empty when parents are granted', () {
      final keys = {
        'settings',
        'reports',
        'settings.system',
        'reports.employee',
      };
      expect(unreachableChildKeys(keys), isEmpty);
      expect(hasUnreachableChildKeys(keys), isFalse);
    });

    test('empty when no sub-tab keys selected', () {
      expect(unreachableChildKeys({'pos'}), isEmpty);
    });
  });
}
