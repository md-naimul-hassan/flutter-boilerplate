## Code style

Match the file you're editing. `analysis_options.yaml` enforces single quotes, trailing commas,
`const`, final locals, return types and braces. `fvm flutter analyze` must show no new issues.

- Import UI from `package:material_ui/material_ui.dart` (and `cupertino_ui`), never
  `package:flutter/material.dart`, which is deprecated in Flutter 3.50.1.
- Inside `lib/`, use relative imports. Tests use `package:flutter_boilerplate/...`.
- File names are `snake_case`; class and file naming follow `ARCHITECTURE.md` §3.
- Use dot shorthands (`.symmetric(...)`, `.start`) and private named params
  (`required this._signIn`) where the surrounding code does.
- Colors, strings, asset paths and endpoints come from `lib/app/constants/`. Sizes use
  flutter_screenutil (`.w`, `.h`, `.sp`, `.r`); spacing uses `20.height` / `12.width`.
  Literal sizes passed to `CommonText` (e.g. `fontSize: 16`) are the existing pattern.
- For new UI, prefer small widget classes over methods that return `Widget`. Don't convert existing `_buildX` methods.
- Avoid `!` in new code unless the value is guaranteed (e.g. `_formKey.currentState!.validate()`).
- Dispose controllers. Close blocs the screen created; never close shared flow blocs.
- No `print`. Use `logDebug` / `logInfo` / `logWarning` / `logError` from `lib/core/utils/logger.dart`.
