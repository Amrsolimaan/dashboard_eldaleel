# El-Daleel Admin Panel - Deployment Checklist

## Pre-Deployment Checklist

### ☐ 1. Database Setup

#### Run Migrations
- [ ] Applied `001_create_backup_records_table.sql`
- [ ] Applied `002_create_migration_logs_table.sql`
- [ ] Verified tables exist:
  ```sql
  SELECT table_name FROM information_schema.tables 
  WHERE table_schema = 'public' 
  AND table_name IN ('backup_records', 'migration_logs');
  ```
- [ ] Verified foreign key constraints
- [ ] Verified indexes are created
- [ ] Verified RLS policies are enabled

#### Test Database
- [ ] Insert test backup record manually
- [ ] Verify cascade deletion works
- [ ] Test migration_logs insert

### ☐ 2. Edge Function Deployment

#### Deploy Function
- [ ] Installed Supabase CLI
- [ ] Logged into Supabase: `supabase login`
- [ ] Linked project: `supabase link --project-ref <ref>`
- [ ] Deployed function: `supabase functions deploy migrate_backups`
- [ ] Set admin secret: `supabase secrets set ADMIN_SECRET=ElDaleel2024Admin`

#### Test Function
- [ ] Function appears in dashboard
- [ ] Test with curl/Postman
- [ ] Verify admin secret validation works
- [ ] Verify error responses
- [ ] Check function logs: `supabase functions logs migrate_backups`

### ☐ 3. Flutter App Configuration

#### Code Review
- [ ] Verified Supabase URL in `api_constants.dart`
- [ ] Verified Supabase anon key in `api_constants.dart`
- [ ] Verified admin secret matches Edge Function
- [ ] All imports are correct
- [ ] No compilation errors: `flutter analyze`
- [ ] No diagnostic warnings

#### Dependencies
- [ ] Run `flutter pub get`
- [ ] Verify all packages downloaded
- [ ] Check pubspec.yaml for conflicts

### ☐ 4. Build & Run

#### Development Build
- [ ] Build succeeds: `flutter build apk --debug`
- [ ] Or build for your platform: `flutter build windows`
- [ ] App launches without errors
- [ ] No runtime exceptions in console

#### Hot Reload Test
- [ ] Hot reload works: Press `r`
- [ ] Hot restart works: Press `R`
- [ ] Changes reflect immediately

## Functional Testing Checklist

### ☐ 5. Authentication

- [ ] Admin login screen appears
- [ ] Correct password accepted
- [ ] Wrong password rejected
- [ ] Session persists (close/reopen app)
- [ ] Logout works (if implemented)

### ☐ 6. Customer List (Tab 2)

#### Basic Display
- [ ] Customers load successfully
- [ ] Customer cards display correctly
- [ ] Status badges show (active/unused/revoked)
- [ ] Customer names, emails, phones display

#### Search Functionality
- [ ] Search by customer name works
- [ ] Search by email works
- [ ] Search by phone works
- [ ] Search by UUID works (partial match)
- [ ] Search by hardware fingerprint works
- [ ] Empty search shows all customers

#### Filters
- [ ] "All" filter works
- [ ] "Active" filter shows only active
- [ ] "Inactive" filter shows non-active
- [ ] "Expiring" filter shows expiring soon
- [ ] Filter + search work together

#### Expand/Collapse
- [ ] Customer card expands on tap
- [ ] Shows action chips: View Backups, Delete Customer
- [ ] Shows all licenses for customer
- [ ] License details display:
  - [ ] UUID with copy button
  - [ ] Activation date
  - [ ] Hardware fingerprint (if activated)
  - [ ] Expiry date or "Lifetime"
  - [ ] Status indicators

#### Copy Functionality
- [ ] Tap UUID copies full ID to clipboard
- [ ] Snackbar confirms: "تم نسخ معرف الترخيص"
- [ ] Paste works in another app
- [ ] Tap hardware fingerprint copies
- [ ] Snackbar confirms: "تم نسخ بصمة الجهاز"

### ☐ 7. Backup Inspector

#### Navigation
- [ ] "عرض النسخ الاحتياطية" button visible when card expanded
- [ ] Button navigates to BackupInspectorScreen
- [ ] Screen shows correct customer info at top

#### Display
- [ ] Customer info card shows:
  - [ ] Customer name
  - [ ] Email
  - [ ] Phone
  - [ ] License ID (UUID) with copy
  - [ ] Hardware fingerprint with copy
- [ ] Backup list displays or empty state shows
- [ ] Each backup shows:
  - [ ] File name
  - [ ] Drive file ID (with copy button)
  - [ ] File size (formatted)
  - [ ] Status badge (color-coded)
  - [ ] Created timestamp
  - [ ] Updated timestamp

#### Functionality
- [ ] Copy Drive file ID works
- [ ] Snackbar confirms copy
- [ ] Pull-to-refresh works
- [ ] Loading indicator shows while refreshing
- [ ] Back button returns to customer list

#### Empty State
- [ ] Shows when no backups exist
- [ ] Displays icon and message
- [ ] Message: "لا توجد نسخ احتياطية"

### ☐ 8. Backup Migration (Tab 3)

#### Step 1: Selection
- [ ] Migration screen loads
- [ ] Source license dropdown works
- [ ] Shows customer name + UUID preview
- [ ] Destination license dropdown works
- [ ] "Next" button disabled until both selected
- [ ] "Next" button enabled when both selected

#### Validation
- [ ] Cannot select same license for source and destination
- [ ] Error message shows: "لا يمكن نقل النسخ الاحتياطية إلى نفس الترخيص"
- [ ] Error displayed as snackbar

#### Step 2: Preview
- [ ] Source license info displays:
  - [ ] Customer name
  - [ ] Email
  - [ ] UUID (truncated)
  - [ ] Status
- [ ] Arrow/indicator between source and destination
- [ ] Destination license info displays
- [ ] Backup count shows (e.g., "42 نسخة احتياطية")
- [ ] Warning message visible
- [ ] "Cancel" button works (returns to step 1)
- [ ] "Execute Migration" button works

#### Confirmation Dialog
- [ ] Dialog appears when clicking "Execute"
- [ ] Shows migration details
- [ ] Shows backup count
- [ ] "Cancel" button closes dialog
- [ ] "Confirm" button proceeds

#### Execution
- [ ] Loading indicator shows during migration
- [ ] Button disabled during execution
- [ ] Success screen appears on success
- [ ] Error snackbar appears on failure

#### Step 3: Success
- [ ] Large checkmark displayed
- [ ] Success message: "تمت العملية بنجاح"
- [ ] Migrated count shown
- [ ] Source customer name shown
- [ ] Destination customer name shown
- [ ] "New Migration" button works

### ☐ 9. Delete Customer

#### Basic Flow
- [ ] "حذف العميل" button visible in expanded card
- [ ] Dialog appears on click
- [ ] Warning message displays
- [ ] Checkbox for backup metadata visible
- [ ] Checkbox label explains behavior
- [ ] "Cancel" button closes dialog
- [ ] "Delete Permanently" button works

#### With Backup Metadata
- [ ] Check the checkbox
- [ ] Confirm deletion
- [ ] Customer deleted
- [ ] Backup metadata deleted
- [ ] Success snackbar: "تم حذف العميل بنجاح"
- [ ] Customer removed from list
- [ ] Related records deleted (check database)

#### Without Backup Metadata
- [ ] Leave checkbox unchecked
- [ ] Confirm deletion
- [ ] Customer deleted
- [ ] Backup metadata preserved (check database)
- [ ] Success snackbar appears
- [ ] Customer removed from list

### ☐ 10. License Operations

#### Revoke License
- [ ] Menu button (⋮) works on each license
- [ ] "Revoke" option visible for non-revoked licenses
- [ ] Confirmation dialog appears
- [ ] License revoked successfully
- [ ] Status updates to "Revoked"
- [ ] Status badge turns red

#### Reset License
- [ ] "Reset" option visible in menu
- [ ] Confirmation dialog appears
- [ ] License reset successfully
- [ ] Status updates to "Unused"
- [ ] Hardware fingerprint cleared
- [ ] Activation date cleared

#### Delete Single License
- [ ] "Delete" option visible in menu
- [ ] Confirmation dialog appears
- [ ] License deleted successfully
- [ ] Removed from list
- [ ] Customer still exists if has other licenses

## Performance Testing

### ☐ 11. Performance Checks

- [ ] App launches in < 3 seconds
- [ ] Customer list loads in < 2 seconds
- [ ] Search results appear instantly (< 500ms)
- [ ] Backup inspector loads in < 2 seconds
- [ ] Migration executes in < 5 seconds
- [ ] No memory leaks (check Flutter DevTools)
- [ ] Smooth scrolling (60 FPS)
- [ ] No ANR (Application Not Responding) issues

## Security Testing

### ☐ 12. Security Verification

#### Admin Authentication
- [ ] Cannot bypass login screen
- [ ] Wrong password doesn't grant access
- [ ] Session expires appropriately

#### Admin Secret
- [ ] Admin secret not visible in network logs
- [ ] Edge Function rejects wrong secret
- [ ] Returns 401 Unauthorized for invalid secret

#### Data Access
- [ ] Cannot access other admin data
- [ ] RLS policies enforced
- [ ] Service role key not in client code

## Error Handling

### ☐ 13. Error Scenarios

#### Network Errors
- [ ] Disconnect network
- [ ] App shows appropriate error message
- [ ] Reconnect network
- [ ] Retry works

#### Invalid Data
- [ ] Try migrating to non-existent license
- [ ] Error message displayed
- [ ] App doesn't crash

#### Edge Function Errors
- [ ] Edge Function returns 500
- [ ] App shows user-friendly error
- [ ] Can retry operation

## Database Verification

### ☐ 14. Database Integrity

#### After Migration
```sql
-- Verify backups moved
SELECT license_id, COUNT(*) 
FROM backup_records 
GROUP BY license_id;

-- Check migration log created
SELECT * FROM migration_logs 
ORDER BY performed_at DESC 
LIMIT 1;
```
- [ ] Backup records have new license_id
- [ ] Migration log entry exists
- [ ] Status is 'success'
- [ ] Backup count is correct

#### After Customer Deletion (with backup metadata)
```sql
-- Verify customer deleted
SELECT * FROM licenses WHERE id = '<deleted-id>';

-- Verify backups deleted
SELECT * FROM backup_records WHERE license_id = '<deleted-id>';

-- Verify activation history deleted
SELECT * FROM activation_history WHERE license_id = '<deleted-id>';
```
- [ ] License doesn't exist
- [ ] Backup records don't exist
- [ ] Activation history doesn't exist

#### After Customer Deletion (without backup metadata)
```sql
-- Verify backups preserved
SELECT * FROM backup_records WHERE license_id = '<deleted-id>';
```
- [ ] Backup records still exist
- [ ] License is deleted

## Production Readiness

### ☐ 15. Final Checks

#### Code Quality
- [ ] No TODO comments left
- [ ] No debug print statements
- [ ] No commented-out code
- [ ] Code formatted: `dart format lib/`
- [ ] No warnings: `flutter analyze`

#### Documentation
- [ ] README updated
- [ ] API documentation complete
- [ ] Setup guide reviewed
- [ ] Troubleshooting guide complete

#### Monitoring
- [ ] Supabase logging enabled
- [ ] Error tracking configured (optional)
- [ ] Analytics configured (optional)

#### Backup
- [ ] Database backup created
- [ ] Code committed to Git
- [ ] Environment variables documented
- [ ] Deployment notes written

### ☐ 16. Deployment

#### Build Production
- [ ] Build release version:
  ```bash
  flutter build apk --release  # Android
  flutter build windows --release  # Windows
  ```
- [ ] Test release build
- [ ] No debug symbols exposed
- [ ] App size reasonable

#### Final Deployment
- [ ] Deploy to target device/store
- [ ] Verify app installs correctly
- [ ] Perform smoke test
- [ ] Monitor for errors in first hour

## Post-Deployment

### ☐ 17. Monitor & Maintain

#### First 24 Hours
- [ ] Check Edge Function logs
- [ ] Monitor database performance
- [ ] Watch for error spikes
- [ ] Verify user feedback

#### First Week
- [ ] Review migration logs
- [ ] Check for failed operations
- [ ] Optimize slow queries
- [ ] Address user issues

#### Ongoing
- [ ] Regular database backups
- [ ] Keep dependencies updated
- [ ] Monitor app performance
- [ ] Plan future enhancements

---

## Sign-off

| Role | Name | Date | Signature |
|------|------|------|-----------|
| Developer | | | |
| QA Tester | | | |
| Product Owner | | | |
| Deployment Engineer | | | |

---

**Deployment Status**: ☐ Not Started / ☐ In Progress / ☐ Complete

**Last Updated**: 2026-07-26
