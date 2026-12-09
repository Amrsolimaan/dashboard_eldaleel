# El-Daleel Admin Panel - Architecture Diagram

## System Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Flutter Admin App (Client)                    │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌────────────┐  ┌────────────┐  ┌─────────────────────┐       │
│  │  Generate  │  │  Customers │  │  Backup Migration   │       │
│  │    Key     │  │  (Licenses)│  │                     │       │
│  └────────────┘  └────────────┘  └─────────────────────┘       │
│       Tab 1           Tab 2              Tab 3                   │
│                         │                   │                    │
│                         │                   │                    │
│                    ┌────▼───────────────────▼────┐              │
│                    │  Backup Inspector Screen    │              │
│                    │  (View customer backups)    │              │
│                    └─────────────────────────────┘              │
│                                                                   │
└───────────────────────────┬───────────────────────────────┬─────┘
                            │                               │
                            │ Direct Supabase Client        │ HTTP Request
                            │ (CRUD Operations)             │ (Edge Functions)
                            │                               │
                    ┌───────▼────────┐              ┌───────▼──────────┐
                    │                │              │                  │
                    │   Supabase     │              │  Edge Functions  │
                    │   PostgreSQL   │              │   (Deno Runtime) │
                    │                │              │                  │
                    └───────┬────────┘              └───────┬──────────┘
                            │                               │
                            │                               │
                    ┌───────▼────────────────────────────────▼──────────┐
                    │                                                    │
                    │              Supabase Backend                      │
                    │                                                    │
                    │  ┌─────────────┐  ┌────────────────┐             │
                    │  │  licenses   │  │ backup_records │             │
                    │  │             │  │                │             │
                    │  │ - id (PK)   │◄─┤ - license_id   │             │
                    │  │ - key_hash  │  │ - file_name    │             │
                    │  │ - status    │  │ - drive_file_id│             │
                    │  │ - hw_finger │  │ - file_size    │             │
                    │  │ - customer  │  │ - status       │             │
                    │  └─────────────┘  └────────────────┘             │
                    │                                                    │
                    │  ┌─────────────┐  ┌────────────────┐             │
                    │  │migration_logs│ │activation_hist │             │
                    │  │             │  │                │             │
                    │  │ - source_id │  │ - license_id   │             │
                    │  │ - dest_id   │  │ - hw_finger    │             │
                    │  │ - backup_ct │  │ - timestamp    │             │
                    │  │ - status    │  │                │             │
                    │  └─────────────┘  └────────────────┘             │
                    │                                                    │
                    └────────────────────────────────────────────────────┘
```

## Data Flow Diagrams

### 1. View Backups Flow

```
User Action                    Flutter App                  Supabase
─────────────────────────────────────────────────────────────────────

Click "View Backups"    →   Navigate to
                            BackupInspectorScreen
                                    │
                                    ├→ Create
                                    │  BackupInspectorCubit
                                    │
                                    ├→ Call load()
                                    │
                                    └→ BackupService
                                       .getBackupsByLicenseId()
                                                │
                                                └──────────→  SELECT * FROM
                                                              backup_records
                                                              WHERE license_id = ?
                                                                     │
Display backup list     ←───────────────────────────────────────────┘
or empty state                  (Returns list or [])
```

### 2. Migrate Backups Flow

```
User Action                    Flutter App              Edge Function           Database
──────────────────────────────────────────────────────────────────────────────────────

Select licenses      →   MigrationCubit
                         .selectLicenses()
                                │
                                ├→ Validate IDs
                                │  (not equal)
                                │
                                └→ BackupService
                                   .getBackupCount()
                                            │
                                            └────────→  (DB query)  →  Count backups
                                                                             │
Show preview         ←──────────────────────────────────────────────────────┘
                                                        (returns count)

Click "Execute"      →   Confirmation Dialog
                                │
Confirm              →   MigrationService
                         .migrateBackups()
                                │
                                └──────────────────→  POST /migrate_backups
                                                      {source, dest, secret}
                                                              │
                                                              ├→ Validate secret
                                                              │
                                                              ├→ Check licenses exist
                                                              │
                                                              ├→ UPDATE backup_records
                                                              │  SET license_id = dest
                                                              │  WHERE license_id = src
                                                              │       │
                                                              │       └────────→  Transaction
                                                              │
                                                              ├→ INSERT migration_logs
                                                              │       │
                                                              │       └────────→  Audit log
                                                              │
Success message      ←────────────────────────────────────────┘
(shows migrated count)              {success, migrated_count}
```

### 3. Delete Customer Flow

```
User Action                    Flutter App                     Supabase
──────────────────────────────────────────────────────────────────────

Click "Delete        →   Show confirmation dialog
Customer"                with checkbox for backup metadata
                                │
Check backup         →   Set deleteBackupMetadata flag
metadata option

Confirm deletion     →   LicensesCubit
                         .deleteCustomer()
                                │
                                └→ LicensesService
                                   .deleteCustomer()
                                        │
                                        ├→ If deleteBackupMetadata:
                                        │  DELETE FROM backup_records
                                        │  WHERE license_id = ?
                                        │           │
                                        │           └────────→  (DB delete)
                                        │
                                        ├→ DELETE FROM activation_history
                                        │  WHERE license_id = ?
                                        │           │
                                        │           └────────→  (DB delete)
                                        │
                                        └→ DELETE FROM licenses
                                           WHERE id = ?
                                                    │
Customer removed     ←──────────────────────────────┘
from list                        (CASCADE deletes related records)
```

## Component Interaction

### Licenses Screen Enhancement

```
┌──────────────────────────────────────────────────────────┐
│              LicensesScreen (Tab 2)                      │
├──────────────────────────────────────────────────────────┤
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  Search Bar (by name, email, phone, UUID, hw)  │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  Filters: All | Active | Inactive | Expiring   │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Customer Card (Collapsed)                        │  │
│  │  ├─ Status Badge                                 │  │
│  │  ├─ Customer Name                                │  │
│  │  ├─ Phone / Email                                │  │
│  │  └─ "X keys • Y active"                          │  │
│  │                                                   │  │
│  │ [Click to expand]                                │  │
│  │                                                   │  │
│  │ Customer Card (Expanded)                         │  │
│  │  ├─ Action Chips:                                │  │
│  │  │   [View Backups] [Delete Customer]           │  │
│  │  ├─────────────────────────────────────────     │  │
│  │  │                                               │  │
│  │  │  License 1                                    │  │
│  │  │   ├─ UUID: 12345678... [copy]               │  │
│  │  │   ├─ Activated: 15/01/2024                   │  │
│  │  │   ├─ Fingerprint: abc123... [copy]          │  │
│  │  │   └─ [⋮ Menu: Revoke|Reset|Delete]          │  │
│  │  │                                               │  │
│  │  │  License 2                                    │  │
│  │  │   └─ ...                                      │  │
│  │  │                                               │  │
│  │  └─────────────────────────────────────────     │  │
│  └──────────────────────────────────────────────────┘  │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

### Migration Screen Layout

```
┌──────────────────────────────────────────────────────────┐
│          BackupMigrationScreen (Tab 3)                   │
├──────────────────────────────────────────────────────────┤
│                                                          │
│  Step 1: License Selection                              │
│  ┌────────────────────────────────────────────────┐    │
│  │  Source License (Migrate From)                 │    │
│  │  [▼ Dropdown: Customer Name + UUID Preview]    │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  Destination License (Migrate To)              │    │
│  │  [▼ Dropdown: Customer Name + UUID Preview]    │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  [Next Button]                                          │
│                                                          │
├──────────────────────────────────────────────────────────┤
│                                                          │
│  Step 2: Preview & Confirm                              │
│  ┌────────────────────────────────────────────────┐    │
│  │  Source License Info                           │    │
│  │  ├─ Name: Customer A                           │    │
│  │  ├─ Email: a@example.com                       │    │
│  │  └─ UUID: 12345678-...                         │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│                       ↓ (Arrow)                          │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  Destination License Info                      │    │
│  │  ├─ Name: Customer B                           │    │
│  │  └─ UUID: 87654321-...                         │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  📦 Backup Count: 42 backups                   │    │
│  └────────────────────────────────────────────────┘    │
│                                                          │
│  [Cancel] [Execute Migration]                          │
│                                                          │
├──────────────────────────────────────────────────────────┤
│                                                          │
│  Step 3: Success                                        │
│                                                          │
│              ✅ (Large checkmark)                        │
│                                                          │
│          Migration Successful!                          │
│      42 backups migrated                                │
│      From: Customer A                                   │
│      To: Customer B                                     │
│                                                          │
│  [New Migration Button]                                 │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

## State Management

### BLoC Pattern Architecture

```
┌────────────────────────────────────────────────────┐
│                  Presentation Layer                 │
├────────────────────────────────────────────────────┤
│                                                     │
│  Screen Widget                                     │
│       │                                            │
│       ├→ BlocProvider(create: Cubit)               │
│       │                                            │
│       └→ BlocBuilder/BlocConsumer                  │
│                   │                                │
│                   ├→ Listen to State               │
│                   └→ Call Cubit methods            │
│                                                     │
└──────────────────────┬──────────────────────────────┘
                       │
┌──────────────────────▼──────────────────────────────┐
│                   Business Logic                    │
├────────────────────────────────────────────────────┤
│                                                     │
│  Cubit (extends Bloc)                              │
│       │                                            │
│       ├→ Manages State                             │
│       ├→ Handles user events                       │
│       ├→ Calls Service methods                     │
│       └→ Emits new states                          │
│                                                     │
└──────────────────────┬──────────────────────────────┘
                       │
┌──────────────────────▼──────────────────────────────┐
│                    Data Layer                       │
├────────────────────────────────────────────────────┤
│                                                     │
│  Service                                           │
│       │                                            │
│       ├→ Supabase Client API                       │
│       ├→ HTTP Requests (Edge Functions)            │
│       └→ Returns Models                            │
│                                                     │
└─────────────────────────────────────────────────────┘
```

## Security Layers

```
┌─────────────────────────────────────────────────────┐
│               Flutter Client (Admin App)            │
│                                                     │
│  ✓ Admin Authentication (Password)                 │
│  ✓ Obfuscated Admin Secret                        │
│  ✓ Confirmation Dialogs                            │
│  ✗ NO Service Role Key                             │
│                                                     │
└──────────────────────┬──────────────────────────────┘
                       │
                       │ HTTPS Only
                       │
┌──────────────────────▼──────────────────────────────┐
│              Supabase Edge Function                 │
│                                                     │
│  ✓ Admin Secret Validation                         │
│  ✓ Service Role Key (Backend Only)                 │
│  ✓ Input Validation                                │
│  ✓ Transaction Safety                              │
│                                                     │
└──────────────────────┬──────────────────────────────┘
                       │
┌──────────────────────▼──────────────────────────────┐
│              PostgreSQL Database                    │
│                                                     │
│  ✓ Row Level Security (RLS)                        │
│  ✓ Foreign Key Constraints                         │
│  ✓ Cascade Deletion                                │
│  ✓ Indexed Queries                                 │
│  ✓ Audit Logging                                   │
│                                                     │
└─────────────────────────────────────────────────────┘
```

## Error Handling Flow

```
User Action → Flutter App → Service → Backend
     │            │           │         │
     │            │           │         └→ Database Error
     │            │           │                │
     │            │           │                └→ Throw Exception
     │            │           │
     │            │           └→ Catch Exception
     │            │                    │
     │            │                    ├→ Log Error
     │            │                    └→ Return Error
     │            │
     │            └→ Catch in Cubit
     │                     │
     │                     ├→ Emit Error State
     │                     └→ Return user-friendly message
     │
     └→ BlocConsumer/BlocBuilder
              │
              └→ Show SnackBar or Error Widget
                       │
                       └→ Arabic error message
```

---

This architecture follows Flutter/BLoC best practices with:
- ✅ Separation of concerns
- ✅ Unidirectional data flow
- ✅ Testable business logic
- ✅ Reactive UI updates
- ✅ Clean error handling
- ✅ Security-first design
