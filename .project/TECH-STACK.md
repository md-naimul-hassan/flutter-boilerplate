## Tech stack

- Flutter 3.50.1 / Dart 3.14, managed with **FVM** (pinned in `.fvmrc`)
- UI: `material_ui` / `cupertino_ui`, `flutter_screenutil` (design size 428×926), `google_fonts`
- State management: `flutter_bloc` (Bloc only) + `equatable`
- Dependency injection: `get_it`
- Routing: `go_router`
- HTTP: `dio` (+ `pretty_dio_logger` in debug)
- Realtime: `socket_io_client`
- Storage: `flutter_secure_storage` (tokens), `shared_preferences` (cached user profile)
