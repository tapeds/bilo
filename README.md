# bilo

A native SwiftUI personal finance app for iPhone and iPad.

## Requirements

- Xcode 26.1 or later
- iOS 17.0 or later

## Project layout

- `bilo/App` contains app startup and the main tab interface.
- `bilo/Core` contains design tokens, domain logic, SwiftData models, and schema configuration.
- `bilo/Features` contains screens and sheets grouped by feature.
- `bilo/Shared/Components` contains reusable SwiftUI views.
- `bilo/Resources` contains the asset catalog.
- `biloTests` contains unit tests; `biloUITests` contains UI tests.

The app uses SwiftData for local persistence. Its schema starts at version 1 in `bilo/Core/Persistence/FinanceSchema.swift`; add a new `VersionedSchema` and migration stage there when changing persisted models.
