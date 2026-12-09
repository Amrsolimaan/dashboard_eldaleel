# Admin Panel - Complete License Management Implementation

## Overview

This implementation provides comprehensive license management capabilities for the El-Daleel POS Admin Panel, including customer management, backup inspection, and backup migration between licenses.

## Features Implemented

### 1. Customer Management

#### Delete Customer Functionality
- **Location**: `lib/features/licenses/presentation/screens/licenses_screen.dart`
- **Features**:
  - Permanently delete any customer and their license
  - Optional deletion of backup metadata (Google Drive files are NOT automatically deleted)
  - Cascading deletion of related records (activation history, allocations)
  - Confirmation dialog with checkbox for backup metadata deletion
  - Success/error notifications

#### Enhanced Customer Display
- Shows internal `license_id` (UUID) for every customer
- Copy-to-clipboard functionality for license ID and hardware fingerprint
- Displays hardware fingerprint with copy button
- Enhanced search by:
  - License Key
  - Customer Name
  - Email
  - Phone
  - License ID (UUID)
  - Hardware Fingerprint

### 2. Backup Inspector

#### Location
- Screen: `lib/features/backups/presentation/screens/backup_inspector_screen.dart`
- Service: `lib/features/backups/data/backup_service.dart`
- Cubit: `lib/features/backups/presentation/cubit/backup_inspector_cubit.dart`

#### Features
- View all backup records linked to a specific license
- Display backup information:
  - File Name
  - Drive File ID (with copy button)
  - File Size (formatted in KB/MB/GB)
  - Status (Pending/Completed/Failed)
  - Created At timestamp
  - Last Updated timestamp
- Customer information card showing:
  - Customer name, email, phone
  - License ID (UUID) with copy button
  - Hardware fingerprint with copy button
- Pull-to-refresh functionality
- Empty state when no backups exist

#### Access
- From customer card in Licenses screen, click "عرض النسخ الاحتياطية" button

### 3. Backup Migration Tool

#### Location
- Screen: `lib/features/migration/presentation/screens/backup_migration_screen.dart`
- Service: `lib/features/migration/data/migration_service.dart`
- Cubit: `lib/features/migration/presentation/cubit/migration_cubit.dart`
- Edge Function: `supabase/functions/migrate_backups/index.ts`

#### Features
- **Step 1: License Selection**
  - Select source license (migrate from)
  - Select destination license (migrate to)
  - Dropdown showing customer name and UUID preview
  - Validation prevents migrating to same license

- **Step 2: Validation & Preview**
  - Display source license information
  - Display destination license information
  - Show count of backup records to migrate
  - Visual confirmation with arrow indicator
  - Cancel or proceed to migration

- **Step 3: Execution**
  - Transaction-safe migration in Supabase Edge Function
  - Updates all backup_records.license_id in single transaction
  - Automatic audit logging to migration_logs table
  - Success/failure notifications
  - Detailed migration results

- **Step 4: Results**
  - Success screen showing:
    - Number of backups migrated
    - Source customer name
    - Destination customer name
  - Option to perform new migration

#### Safety Features
- Confirmation dialog before execution
- Prevents self-migration (same source and destination)
- Transaction-safe operations
- Automatic audit logging
- Error handling with user-friendly Arabic messages
- Loading states during async operations

### 4. Database Schema

#### backup_records Table
```sql
- id (UUID, primary key)
- license_id (UUID, foreign key → licenses.id, CASCADE DELETE)
- file_name (TEXT)
- drive_file_id (TEXT)
- file_size (BIGINT)
- status (TEXT: 'pending', 'completed', 'failed')
- created_at (TIMESTAMPTZ)
- updated_at (TIMESTAMPTZ, auto-updated)
```

**Indexes**:
- license_id
- drive_file_id
- status
- created_at (DESC)

**Note**: The `backup_records` table remains linked to `license_id`. When a backup is migrated, only the `license_id` reference is updated. Google Drive files are NOT deleted automatically.

#### migration_logs Table
```sql
- id (UUID, primary key)
- source_license_id (UUID)
- destination_license_id (UUID)
- backup_count (INTEGER)
- status (TEXT: 'success', 'failed')
- performed_by (TEXT)
- performed_at (TIMESTAMPTZ)
- error_message (TEXT, nullable)
```

**Indexes**:
- source_license_id
- destination_license_id
- performed_at (DESC)
- status

### 5. Supabase Edge Function

#### migrate_backups
**Endpoint**: `/functions/v1/migrate_backups`

**Request**:
```json
{
  "source_license_id": "uuid",
  "destination_license_id": "uuid",
  "admin_secret": "ElDaleel2024Admin"
}
```

**Response**:
```json
{
  "success": true,
  "migrated_count": 42,
  "source_license_name": "Customer A",
  "destination_license_name": "Customer B"
}
```

**Features**:
- Admin secret validation
- License existence verification
- Transaction-safe batch update
- Automatic audit logging
- Comprehensive error handling
- CORS support

## UI Navigation

### Main App Structure
```
HomeScreen (TabBar)
├── Tab 1: توليد مفتاح (Generate Key)
├── Tab 2: العملاء (Customers/Licenses)
│   └── Customer Card
│       ├── عرض النسخ الاحتياطية → BackupInspectorScreen
│       └── حذف العميل → Delete Customer Dialog
└── Tab 3: نقل النسخ (Backup Migration)
    └── BackupMigrationScreen
```

## Services Architecture

### LicensesService
**File**: `lib/features/licenses/data/licenses_service.dart`

**Methods**:
- `getLicenses()` - Fetch all licenses
- `revokeLicense(licenseId)` - Revoke a license
- `resetLicense(licenseId)` - Reset license for reactivation
- `deleteLicense(licenseId)` - Delete single license
- `deleteCustomer(licenseId, deleteBackupMetadata)` - Delete customer with cascade
- `searchLicenses(query)` - Search licenses by multiple fields

### BackupService
**File**: `lib/features/backups/data/backup_service.dart`

**Methods**:
- `getBackupsByLicenseId(licenseId)` - Fetch all backups for a license
- `getBackupCountByLicenseId(licenseId)` - Count backups for a license

### MigrationService
**File**: `lib/features/migration/data/migration_service.dart`

**Methods**:
- `migrateBackups(sourceLicenseId, destinationLicenseId)` - Execute migration via Edge Function
- `getMigrationLogs()` - Fetch recent migration history (optional, for future use)

## Data Models

### BackupRecordModel
**File**: `lib/core/models/backup_record_model.dart`

**Properties**:
- id, licenseId, fileName, driveFileId
- fileSize, status, createdAt, updatedAt
- formattedSize (computed property)
- statusLabel (localized Arabic)

### MigrationLogModel
**File**: `lib/core/models/migration_log_model.dart`

**Properties**:
- id, sourceLicenseId, destinationLicenseId
- backupCount, status, performedBy
- performedAt, errorMessage
- isSuccess, isFailed (computed)

## Setup Instructions

### 1. Database Setup

Run the migration scripts in your Supabase project:

```bash
# Apply migrations
psql $DATABASE_URL -f supabase/migrations/001_create_backup_records_table.sql
psql $DATABASE_URL -f supabase/migrations/002_create_migration_logs_table.sql
```

Or use Supabase CLI:
```bash
supabase db push
```

### 2. Edge Function Deployment

Deploy the migrate_backups function:

```bash
supabase functions deploy migrate_backups
```

Set environment variables:
```bash
supabase secrets set ADMIN_SECRET=ElDaleel2024Admin
```

### 3. Flutter Dependencies

Already included in `pubspec.yaml`:
- `flutter_bloc` - State management
- `flutter_hooks` - React-style hooks
- `supabase_flutter` - Supabase client
- `http` - HTTP requests for Edge Functions
- `equatable` - Value equality

### 4. Test the Implementation

1. **Customer Deletion**:
   - Open app → العملاء tab
   - Expand customer card
   - Click "حذف العميل"
   - Choose whether to delete backup metadata
   - Confirm deletion

2. **Backup Inspector**:
   - Open app → العملاء tab
   - Expand customer card
   - Click "عرض النسخ الاحتياطية"
   - View backup list or empty state

3. **Backup Migration**:
   - Open app → نقل النسخ tab
   - Select source license
   - Select destination license
   - Click "التالي"
   - Review migration preview
   - Click "تنفيذ النقل"
   - Confirm in dialog
   - View success screen

## Security Considerations

### 1. Admin Secret
- Obfuscated in code using string concatenation
- Validated in Edge Function
- Should be rotated periodically

### 2. Row Level Security (RLS)
- Enabled on backup_records table
- Enabled on migration_logs table
- Service role bypasses RLS for admin operations
- Authenticated users can only read their own data

### 3. Cascade Deletion
- Foreign key with ON DELETE CASCADE
- Ensures referential integrity
- Automatic cleanup of related records

### 4. Audit Logging
- All migrations logged to migration_logs
- Includes timestamp, status, and error messages
- Failed migrations also logged

## Important Notes

### Google Drive Files
⚠️ **WARNING**: When deleting backup metadata or migrating backups, the actual files on Google Drive are NOT automatically deleted. This is intentional to prevent accidental data loss.

To delete Google Drive files, you must:
1. Use Google Drive API separately
2. Implement a manual cleanup process
3. Or handle it through your backup system

### License Architecture
✅ The current licensing architecture remains unchanged:
- `backup_records.license_id` still references `licenses.id`
- Migration only updates the foreign key reference
- No structural changes to existing system

### Performance
- Indexed queries for fast lookup
- Batch operations in single transaction
- Efficient cascade deletion
- Pull-to-refresh for real-time updates

## Future Enhancements

1. **Migration History View**
   - Display past migrations
   - Filter by date/status
   - Export audit logs

2. **Bulk Operations**
   - Migrate multiple licenses at once
   - Batch customer deletion

3. **Google Drive Integration**
   - Optional: Delete Drive files when deleting backup metadata
   - Drive quota monitoring
   - File verification

4. **Advanced Search**
   - Filter by license status
   - Date range filters
   - Export customer list

5. **Analytics Dashboard**
   - Migration statistics
   - Backup size trends
   - Customer growth metrics

## Support

For issues or questions:
1. Check Supabase logs for Edge Function errors
2. Check Flutter console for client-side errors
3. Verify database migrations applied correctly
4. Ensure admin secret is configured properly

## File Structure

```
lib/
├── core/
│   ├── models/
│   │   ├── backup_record_model.dart         [NEW]
│   │   ├── migration_log_model.dart         [NEW]
│   │   └── license_model.dart               [EXISTING]
│   └── constants/
│       └── api_constants.dart               [EXISTING]
├── features/
│   ├── backups/                             [NEW]
│   │   ├── data/
│   │   │   └── backup_service.dart
│   │   └── presentation/
│   │       ├── cubit/
│   │       │   ├── backup_inspector_cubit.dart
│   │       │   └── backup_inspector_state.dart
│   │       └── screens/
│   │           └── backup_inspector_screen.dart
│   ├── migration/                           [NEW]
│   │   ├── data/
│   │   │   └── migration_service.dart
│   │   └── presentation/
│   │       ├── cubit/
│   │       │   ├── migration_cubit.dart
│   │       │   └── migration_state.dart
│   │       └── screens/
│   │           └── backup_migration_screen.dart
│   ├── licenses/                            [ENHANCED]
│   │   ├── data/
│   │   │   └── licenses_service.dart        [UPDATED]
│   │   └── presentation/
│   │       ├── cubit/
│   │       │   └── licenses_cubit.dart      [UPDATED]
│   │       └── screens/
│   │           └── licenses_screen.dart     [UPDATED]
│   └── home/
│       └── home_screen.dart                 [UPDATED]

supabase/
├── functions/
│   └── migrate_backups/
│       └── index.ts                         [NEW]
└── migrations/
    ├── 001_create_backup_records_table.sql  [NEW]
    └── 002_create_migration_logs_table.sql  [NEW]
```

---

**Implementation Date**: 2026-07-26  
**Version**: 1.0.0  
**Language**: Flutter (Dart) + TypeScript (Edge Functions)  
**Database**: PostgreSQL (Supabase)
