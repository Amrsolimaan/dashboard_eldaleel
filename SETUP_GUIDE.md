# El-Daleel Admin Panel - Setup Guide

## Quick Start

### 1. Install Dependencies

```bash
flutter pub get
```

### 2. Database Setup

#### Option A: Using Supabase Dashboard

1. Go to your Supabase project dashboard
2. Navigate to SQL Editor
3. Run the migration scripts in order:
   - `supabase/migrations/001_create_backup_records_table.sql`
   - `supabase/migrations/002_create_migration_logs_table.sql`

#### Option B: Using Supabase CLI

```bash
# Make sure you're linked to your project
supabase link --project-ref <your-project-ref>

# Apply migrations
supabase db push
```

### 3. Deploy Edge Function

```bash
# Deploy the migrate_backups function
supabase functions deploy migrate_backups

# Set the admin secret
supabase secrets set ADMIN_SECRET=ElDaleel2024Admin
```

### 4. Verify Configuration

Check `lib/core/constants/api_constants.dart`:
```dart
static const supabaseUrl = 'https://zsifthqgcuyjoybekarg.supabase.co';
static const supabaseAnonKey = 'sb_publishable_s8xB5WGzmuemeZvrv_hPvg_RhmiCqna';
static const adminSecret = 'ElDaleel2024Admin';
```

### 5. Run the App

```bash
# For Android
flutter run

# For specific device
flutter run -d <device-id>

# For Windows (development)
flutter run -d windows
```

## Testing the Features

### Test 1: View Backups

1. Launch the app
2. Login with admin password
3. Go to "العملاء" (Customers) tab
4. Tap on any customer card to expand
5. Tap "عرض النسخ الاحتياطية" button
6. Verify the backup inspector screen opens
7. Check if backups are displayed or empty state shows

**Expected**: Should display backup list or "لا توجد نسخ احتياطية" message

### Test 2: Backup Migration

1. Go to "نقل النسخ" (Migration) tab
2. Select a source license from dropdown
3. Select a different destination license
4. Tap "التالي" (Next)
5. Review the migration preview screen
6. Verify backup count is displayed
7. Tap "تنفيذ النقل" (Execute Migration)
8. Confirm in dialog
9. Wait for success message

**Expected**: 
- Success message: "تم نقل X نسخة احتياطية بنجاح"
- Green checkmark screen
- Option to perform new migration

### Test 3: Delete Customer

1. Go to "العملاء" tab
2. Expand any customer card
3. Tap "حذف العميل" button
4. Dialog appears with options
5. Optionally check "حذف بيانات النسخ الاحتياطية"
6. Tap "حذف نهائياً"
7. Verify success snackbar appears
8. Verify customer is removed from list

**Expected**: Customer deleted, success message shown

### Test 4: Copy License ID

1. Go to "العملاء" tab
2. Expand any customer card
3. Find the UUID display (e.g., "UUID: 12345678...")
4. Tap on it
5. Verify snackbar: "تم نسخ معرف الترخيص"
6. Paste in another app to verify

**Expected**: Full UUID copied to clipboard

### Test 5: Copy Hardware Fingerprint

1. Go to "العملاء" tab
2. Expand customer card with activated license
3. Find hardware fingerprint row (fingerprint icon)
4. Tap on the fingerprint line
5. Verify snackbar: "تم نسخ بصمة الجهاز"

**Expected**: Hardware fingerprint copied to clipboard

## Troubleshooting

### Issue: "غير مصرح" (Unauthorized) Error

**Solution**:
1. Verify admin secret in Edge Function:
   ```bash
   supabase secrets list
   ```
2. Check if `api_constants.dart` has correct admin secret
3. Redeploy function if needed

### Issue: "الترخيص المصدر غير موجود" (Source License Not Found)

**Solution**:
1. Verify license exists in database
2. Check license ID is correct UUID format
3. Ensure licenses are loaded in dropdown

### Issue: Empty Backup List

**Possible Causes**:
1. No backups exist for this license (expected behavior)
2. backup_records table doesn't exist
3. Foreign key constraint not set up

**Solution**:
```sql
-- Check if table exists
SELECT EXISTS (
  SELECT FROM information_schema.tables 
  WHERE table_name = 'backup_records'
);

-- Check if backups exist
SELECT COUNT(*) FROM backup_records;
```

### Issue: Migration Fails Silently

**Solution**:
1. Check Edge Function logs:
   ```bash
   supabase functions logs migrate_backups
   ```
2. Verify both licenses exist
3. Check network connectivity
4. Verify migration_logs table exists

### Issue: App Won't Build

**Solution**:
```bash
# Clean and rebuild
flutter clean
flutter pub get
flutter run
```

### Issue: Hot Reload Not Working

**Solution**:
1. Stop the app (Ctrl+C)
2. Restart with hot reload enabled:
   ```bash
   flutter run --hot
   ```

## Database Verification

### Check if Tables Exist

```sql
-- List all tables
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public';

-- Should include:
-- - licenses (existing)
-- - backup_records (new)
-- - migration_logs (new)
-- - activation_history (existing)
```

### Check Foreign Key Constraints

```sql
-- Verify backup_records references licenses
SELECT
  tc.constraint_name,
  tc.table_name,
  kcu.column_name,
  ccu.table_name AS foreign_table_name,
  ccu.column_name AS foreign_column_name
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS kcu
  ON tc.constraint_name = kcu.constraint_name
JOIN information_schema.constraint_column_usage AS ccu
  ON ccu.constraint_name = tc.constraint_name
WHERE tc.table_name = 'backup_records'
  AND tc.constraint_type = 'FOREIGN KEY';
```

### Sample Data for Testing

If you need test data:

```sql
-- Insert test backup records
INSERT INTO backup_records (license_id, file_name, drive_file_id, file_size, status)
VALUES 
  ('your-license-uuid-here', 'backup_2024_01_15.db', 'drive_file_id_123', 1048576, 'completed'),
  ('your-license-uuid-here', 'backup_2024_01_20.db', 'drive_file_id_456', 2097152, 'completed'),
  ('your-license-uuid-here', 'backup_2024_01_25.db', 'drive_file_id_789', 1572864, 'pending');
```

Replace `your-license-uuid-here` with an actual license ID from your licenses table.

## Development Tips

### Enable Debug Mode

In `main.dart`, the app already has debug mode enabled by default. To see more detailed logs:

```dart
// Add to main()
debugPrint('App started in debug mode');
```

### Flutter DevTools

Launch DevTools for debugging:
```bash
flutter pub global activate devtools
flutter pub global run devtools
```

### Hot Reload Shortcuts

- **r**: Hot reload
- **R**: Hot restart
- **h**: List hot reload shortcuts
- **q**: Quit

### Useful Flutter Commands

```bash
# Check Flutter setup
flutter doctor

# List connected devices
flutter devices

# Analyze code
flutter analyze

# Format code
dart format lib/

# Generate build
flutter build apk  # Android
flutter build windows  # Windows
```

## Performance Optimization

### Reduce Build Time

1. Use hot reload during development
2. Run `flutter clean` if builds are slow
3. Close unnecessary apps
4. Use a physical device instead of emulator

### Database Query Performance

Indexes are already created in migration scripts for optimal performance:
- `backup_records.license_id`
- `backup_records.created_at`
- `migration_logs.performed_at`

## Security Checklist

- [ ] Admin secret is not hardcoded in plain text
- [ ] Supabase anon key is not exposed publicly
- [ ] Service role key is only in Edge Functions
- [ ] RLS policies are enabled on tables
- [ ] HTTPS is enforced for all API calls
- [ ] Admin authentication is required before access

## Next Steps

After successful setup:

1. **Test all features thoroughly** in development
2. **Create production backups** of your database
3. **Monitor Edge Function logs** for errors
4. **Document any custom changes** you make
5. **Train admin users** on new features
6. **Set up monitoring** for production use

## Getting Help

If you encounter issues:

1. Check the error messages carefully
2. Review Supabase function logs
3. Check Flutter console output
4. Verify database schema is correct
5. Consult the main documentation: `ADMIN_PANEL_IMPLEMENTATION.md`

## Production Deployment

Before deploying to production:

1. **Change admin secret** to a stronger value
2. **Enable analytics** in Supabase dashboard
3. **Set up error tracking** (e.g., Sentry)
4. **Create database backups**
5. **Test on multiple devices**
6. **Document admin procedures**
7. **Set up monitoring alerts**

## Backup Strategy

Recommend backing up:
- Supabase database (automatic in Supabase)
- Edge Function code (in Git)
- Flutter app code (in Git)
- Configuration files
- Admin credentials

---

**Last Updated**: 2026-07-26  
**Flutter Version**: 3.x  
**Supabase Version**: 2.x  
**Support**: Check ADMIN_PANEL_IMPLEMENTATION.md for detailed documentation
