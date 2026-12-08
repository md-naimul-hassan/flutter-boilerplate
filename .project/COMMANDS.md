## Commands

Always use `fvm`. Never call the global `flutter` or `dart`.

| Task | Command |
| --- | --- |
| Install deps | `fvm flutter pub get` |
| Run | `fvm flutter run -d <device>` |
| Analyze | `fvm flutter analyze` |
| All tests | `fvm flutter test` |
| One test file | `fvm flutter test test/path/to/file_test.dart` |
| Format changed files | `fvm dart format <file> ...` |
| Preview lint fixes | `fvm dart fix --dry-run` |
| Clean rebuild | `fvm flutter clean && fvm flutter pub get` |

Don't run `fvm dart format .` or `fvm dart fix --apply` on the whole project: they change files
outside the task. Before finishing, run analyze and the tests.
