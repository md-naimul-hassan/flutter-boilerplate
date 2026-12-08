# AGENTS.md

Guide for AI coding agents in `flutter_boilerplate`: a Flutter app (Android + iOS) with clean
architecture per feature, BLoC, get_it, go_router, Dio and Socket.IO. The backend is not in this repo.

## Project docs

`.project/RULES.md` is mandatory. Read it before any change.

| File | Contents | Read when |
| --- | --- | --- |
| [`.project/RULES.md`](.project/RULES.md) | Scope, reuse, packages, safety, reply format | Before any change |
| [`.project/ARCHITECTURE.md`](.project/ARCHITECTURE.md) | Layout, layer rules, naming, error flow, DI, BLoC | Before any code change |
| [`.project/CODE-STYLE.md`](.project/CODE-STYLE.md) | Dart and widget style | Before writing Dart |
| [`.project/COMMANDS.md`](.project/COMMANDS.md) | fvm commands | Before running anything |
| [`.project/TECH-STACK.md`](.project/TECH-STACK.md) | Versions and packages | Choosing an approach |
| [`.project/NEW-FEATURE-GUIDE.md`](.project/NEW-FEATURE-GUIDE.md) | Checklist and templates | Adding a feature, endpoint, screen or bloc |

If a doc and the code disagree, follow the code and mention the mismatch in your reply.

## Workflow

1. **Locate.** Start from `lib/features/<feature>/` (or `lib/core/` for shared code). Read only the
   files the task touches and their direct imports. Don't scan the whole project.
2. **Reuse.** Check `lib/core/component/`, `lib/core/utils/` and `lib/app/constants/` first.
3. **Change.** Make the smallest change that does the task. Use the nearest similar file as the template.
4. **Verify.** Run `fvm flutter analyze` (no new issues; 2 infos already exist) and `fvm flutter test`.
   Format only the files you changed.
5. **Report.** Use the reply format in `RULES.md`.

**When to ask:** only if the task is ambiguous in a way that changes the result, or it needs a new
package, a change outside the task, or a change to `.fvmrc`, `android/`, `ios/` or `.github/`.
Otherwise make the sensible choice and say what you chose.

## Gotchas

- New bloc: register it in `lib/app/di.dart` **and** add it to `test/app/di_test.dart`.
- New endpoint that sends or returns credentials: add it to `ApiEndPoint.sensitivePaths` so the debug logger skips it.
- Tokens are stored only via `LocalStorage.saveToken` / `saveRefreshToken` (secure storage).
- Navigate with `AppNavigator` and `AppRoutes` constants; pass arguments through `extra`.
- Tests use hand-written fakes (no mock package), plus `SharedPreferences.setMockInitialValues`
  and `FlutterSecureStorage.setMockInitialValues`.
- `README.md` is partly outdated. Trust the code, `pubspec.yaml` and `.fvmrc`.
