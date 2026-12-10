# ড্র ম্যানেজার (Draw Manager) - mobile

Flutter Android app. Backend: `../../supabase`.

## Setup

1. Copy `env/example.json` to `env/dev.json` and fill in `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and the Firebase public client values. `env/dev.json` is git-ignored. Never put secret keys here.
2. `flutter pub get`
3. `flutter run --dart-define-from-file=env/dev.json`

## Checks

    flutter analyze
    flutter test
    flutter build apk --debug --dart-define-from-file=env/dev.json
