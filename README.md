# Tunets — fishing diary

[![CI/CD](https://github.com/VadymMarushka/Tunets/actions/workflows/ci.yml/badge.svg)](https://github.com/VadymMarushka/Tunets/actions/workflows/ci.yml)

A Flutter app for keeping a fishing log: trips, spots, weather, tackle and catches.
Android (Material 3) and Windows (Fluent Design) from one code base.

## Run

`env.json` holds the service keys (copy `env.example.json`); `env/dev.json` or
`env/prod.json` picks the environment.

```bash
# Windows
flutter run -d windows --dart-define-from-file=env/dev.json --dart-define-from-file=env.json
# Android (flavors dev / prod)
flutter run --flavor dev --dart-define-from-file=env/dev.json --dart-define-from-file=env.json
```

## Docs

- [docs/GUIDE.md](docs/GUIDE.md): code guide (Ukrainian)
- [docs/LR7-SETUP.md](docs/LR7-SETUP.md): environments and CI/CD setup (Ukrainian)
