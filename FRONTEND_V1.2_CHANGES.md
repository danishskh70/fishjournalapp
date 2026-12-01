# Fish Khata app 1.2.0: what changed (works with backend v2.1)

Overwrite zip: unzip it over the project folder. Only the files below are replaced or added.
No file was deleted. Your saved login, saved entries and settings on the phone are not touched.

## New screens
| File | What |
|---|---|
| `lib/screens/udhar.dart` | Udhar: people list, one person, one udhar, give / part payment / **Paid everything** (one tap clear) / undo |
| `lib/screens/money.dart` | Expenses and Savings (add, edit, delete) |
| `lib/screens/rates.dart` | Walk-in rates screen + Home reminder when today's rates are missing |
| `lib/screens/activity.dart` | Activity log (what was changed or deleted, old values, reason) |
| `lib/core/ids.dart` | Random key for the server's Idempotency-Key |

## Changed files
| File | Change |
|---|---|
| `lib/core/api.dart` | `API_BASE_URL` can be set at run time (default = live server, unchanged). Idempotency-Key header. Reads the new error format (`code`, `errors`). |
| `lib/core/jobs.dart` | New bills go as ONE request (all fish or none) with their own key. Old saved jobs on the phone still send the old way. |
| `lib/screens/entry.dart` | Purchase: one payment for the whole bill + note. Sale: shows kg in stock, blocks selling more than stock. |
| `lib/screens/opening.dart` | Morning stock is optional: Skip, or "Use yesterday's closing for all". Only chosen fish are saved. |
| `lib/screens/close.dart` | Only fish in today's stock need a number. Money check (walk-in value, expenses, udhar). Retry-safe close. |
| `lib/screens/home.dart` | Works with optional morning stock, older open day, Udhar / Savings cards, Expense and Give udhar buttons, rates reminder |
| `lib/screens/work.dart` | Expense and Give udhar buttons, expenses and udhar in Today so far |
| `lib/screens/entries.dart` | Purchase bills section (edit payment, delete bill), expenses and udhar of the day, bill lines |
| `lib/screens/sheet.dart` | Day sheet shows expenses, udhar, savings, money check, bill payments. Reopen asks for a reason |
| `lib/screens/pay.dart` | Payments are retry-safe (key) and have a note |
| `lib/screens/settings.dart` | New "Money" section: Udhar, Expenses, Savings, Walk-in rates, Activity log |
| `lib/core/config.dart`, `pubspec.yaml` | Version 1.2.0+9, changelog |
| `android/app/src/debug/AndroidManifest.xml` | Debug builds may use http (for a test server on your PC). Release is not changed |
| `test/core/ids_test.dart` | New small test |

## Needs backend v2.1
The new app talks to backend v2.1 (`fish-journal-backend-v2.1.zip`). Do not point 1.2.0 at the old backend.

## Test on your PC (Linux)
```bash
# terminal 1: backend
cd ~/path/to/fish-journal-backend && source venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
# terminal 2: app in the emulator (10.0.2.2 = your PC)
cd ~/path/to/fishjournalapp
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```
Real phone on the same Wi-Fi: use `http://<your-PC-ip>:8000` (`hostname -I`) and `sudo ufw allow 8000/tcp`.
Release APK for live use: build WITHOUT `--dart-define` (uses the live address) or give the live https address.

## Verification status
The release APK has been successfully built and its production signing certificate verified.
`flutter test` passed. `flutter analyze` has no warnings or errors; remaining findings are informational.
Real-device installation and the complete business test day are still pending.

## Test day checklist
1. Login. Home opens. 2. Start day (no morning stock needed). 3. Add morning stock, and also try "Use yesterday's closing".
4. Purchase with 2 fish and ONE payment. 5. Hotel sale with 2 fish; try selling more than stock (must be refused).
6. Add expense, give udhar, part payment, Paid everything. 7. Set walk-in rates. 8. End of Day: check the money check.
9. Day sheet. 10. Reopen (reason asked) and close again. 11. Switch off internet while saving a bill, switch on: saved once.
