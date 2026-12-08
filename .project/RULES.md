## Rules

### Scope
- Change only what the task asks for. No refactors, renames, reformatting or cleanups of unrelated code.
- If the task needs a bigger change than requested, explain why and wait before doing it.
- Keep existing behavior and business logic.
- Keep the architecture and folder layout in `ARCHITECTURE.md`. No new state-management, DI,
  routing, networking or error-handling approach.

### Reuse
- UI: `CommonButton`, `CommonTextField`, `CommonPhoneNumberTextFiled`, `CommonText`, `CommonImage`,
  `CommonLoader`, `ErrorScreen`, `NoData` (`lib/core/component/`). Feedback: `AppSnackbar`.
- Values: `AppColors`, `AppString`, `AppImages`, `AppIcons`, `ApiEndPoint` (`lib/app/constants/`).
  Add a new value there first, then use it.
- If a shared component must change, make the smallest backward-compatible change.
- New shared widget: `lib/core/component/<category>/`. Widget used by one feature:
  `lib/features/<feature>/presentation/widgets/`. Create a new file only when nothing existing fits.

### Packages and config
- Ask before adding or upgrading a package, then use `fvm flutter pub add <package>`.
- Don't change the Flutter version, `.fvmrc`, `android/`, `ios/` or `.github/` unless asked.
- Register new dependencies in `lib/app/di.dart` and routes in `lib/app/router.dart`.
- If code generation is added later, never edit generated files (`*.g.dart`, `*.freezed.dart`).

### Safety
- Never commit secrets, API keys, `.env` files, keystores or `android/key.properties`.
  Never log tokens or personal data.
- Don't commit or push unless asked. Never push to `production`: it deploys to the app stores.

### Reply format
After each task, reply briefly with:
- **Done:** what changed
- **Files:** files modified or created (say what new files are for)
- **Reused:** existing components, constants or handlers used
- **Checks:** commands run and their results, or what couldn't be run
