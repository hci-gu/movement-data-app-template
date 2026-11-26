# Repository guide for agents

## Purpose and starting point

This repository is a reusable research-app template. Its current implementation is an iOS-focused Flutter app for authenticating with BankID through KontoAPI, explicitly accepting study consent, reading Apple Health step data, previewing it, and uploading it to a Go/PocketBase backend. A specific application is created by adding application context and adapting the template to those requirements.

**Read [docs/workflow.md](docs/workflow.md) first for setup and deployment work.** It is the primary workflow guide (VIP), covering PocketBase setup, publishing consent from `context/`, questionnaire seeding, study app icons, builds and verification. Use the detailed resources below for operational details.

Read the relevant creator-supplied application context in `context/` before implementing changes. Developer-maintained guides in `docs/` explain how to work with the template. Template copy, test consent, existing deployment values, and example configuration are starting points that must be reviewed for the intended application.

Read [docs/design-guidelines.md](docs/design-guidelines.md) before adapting UI or copy. Deliver final, source-backed participant content and working enrollment: no invented slogans, unfinished placeholders or “study not open yet” screens added to cover incomplete setup. Record missing requirements in development/delivery documentation and resolve them before calling the app production-ready.

## Markdown resource index

| Resource | Use it for |
| --- | --- |
| [docs/scoliosis-study.md](docs/scoliosis-study.md) | Current study sources, owner decisions, six-measure collection contract, local backend and remaining release conditions. |
| [docs/workflow.md](docs/workflow.md) | Primary setup and deployment workflow, consent publication from context, and study icon generation/export; start here. |
| [docs/app-review-login.md](docs/app-review-login.md) | Temporary BankID-free reviewer login, random database accounts, normal consent/uploads and removal. |
| [docs/test-identities.md](docs/test-identities.md) | Optional PocketBase identity overrides and age/guardian testing with real BankID. |
| [README.md](README.md) | Project overview, quick-start commands, collections, and customization prerequisites. |
| [docs/bankid-testing.md](docs/bankid-testing.md) | BankID configuration, evidence keyring setup, consent publication, local and OpenShift test deployment, API endpoints, and verification commands. Environment-specific values describe the documented test setup. |
| [docs/test-deployment.md](docs/test-deployment.md) | Remote OpenShift test rollout, runtime secrets, existing storage, automatic technical consent, container/provider checks and the remote iPhone command. |
| [docs/bankid-signing-plan.md](docs/bankid-signing-plan.md) | KontoAPI architecture, collection relationships, explicit participant/guardian consent and authentication-attempt persistence. |
| [docs/questionnaire-data.md](docs/questionnaire-data.md) | Turning source questionnaire material into PocketBase definitions, option sets, answer settings, reproducible seed migrations, and verification. |
| [docs/customization.md](docs/customization.md) | Source-editing map, module ownership, session isolation, questionnaire/upload invariants and storage compatibility. |
| [docs/design-guidelines.md](docs/design-guidelines.md) | Required navigation, artwork alignment, status layouts, spacing, factual copy and visual acceptance criteria. |
| [docs/manual-review.md](docs/manual-review.md) | Participant-flow and physical-device review checklist. |
| [docs/app-report.md](docs/app-report.md) | Demo gallery, offline service fixtures, complete screenshot coverage and generating the final `app_report.html`. |
| [docs/app-icons.md](docs/app-icons.md) | Generate study artwork, normalize a 1024px master, install all iOS icon sizes with the checked-in helper, and verify Xcode/App Store assets. |
| [health/README.md](health/README.md) | Bundled Health plugin setup, supported data types, permissions, and usage. Android guidance here describes plugin capabilities; the app's current focus is iOS/Apple Health. |
| [health/CHANGELOG.md](health/CHANGELOG.md) | Bundled Health plugin version history. |
| [ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md](ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md) | Replacing iOS launch-screen assets. |

Keep this index updated when adding or moving template documentation. Application-specific source material belongs in `context/` and may include formats other than Markdown.

## Codebase map

| Location | Responsibility |
| --- | --- |
| `context/` | Creator-supplied application source material, such as ethical approvals and questionnaire specifications. |
| `docs/` | Technical guides maintained by the template developers, including setup, architecture, and questionnaire-data instructions. |
| `lib/main.dart`, `lib/app/` | Startup, lifecycle/links, routes, home checklist composition and Done. `environment.dart` owns build-time URLs. |
| `lib/study/` | Introduction, optional information sheet, study copy and contacts. |
| `lib/main_demo.dart`, `lib/demo/` | Separate demo entry point and shared preview cases; real screens with in-memory sample services. Never imported by production startup. |
| `lib/ui/` | Shared theme, scaffold, card, sheet and formatting helpers. |
| `lib/enrollment/` | BankID authentication, explicit consent, guardian sheet, consent receipt/withdrawal; network operations belong in gateways/controllers. |
| `lib/questionnaires/` | Questionnaire models, rules, gateway, controller, and input widgets. |
| `lib/session/`, `lib/infrastructure/` | Typed sessions, verified access, expiry and persistence; shared provider-owned Dio and storage primitives. No feature-reset imports in session. |
| `lib/steps/` | Health reader, summary/chart, compressed upload, scoped completion persistence and home card. |
| `api/main.go` | PocketBase entry point, migrations, study service, and route registration. |
| `api/internal/study/` | Consent, participant sessions, guardians, encrypted authentication and consent evidence, administration, and configuration. |
| `api/internal/kontoapi/` | ADFS/KontoAPI authentication and QR provider client. |
| `api/internal/questionnaires/` | Questionnaire definition parsing and validation; `testdata/` contains synthetic test fixtures only. |
| `api/internal/schema/`, `api/migrations/` | Collection schema, schema/data migrations, and questionnaire seeds. |
| `api/upload_routes.go`, `api/upload_storage.go` | Upload authorization, metadata, raw chunk storage, and researcher export. |
| `health/` | Local Flutter Health plugin used through a path dependency in `pubspec.yaml`. |
| `ios/`, `android/`, `web/`, `assets/` | Platform projects and assets; validate platform support for the intended app. |
| `deploy/`, `api/Dockerfile` | Deployment manifest, Flutter test configuration, test consent, and backend image build. |
| `scripts/` | Study keyring generation, iOS BankID associated-domain configuration, app icon preparation/validation and app report helpers. |
| `test/`, Go `*_test.go` files under `api/` | Flutter feature/controller/gateway/routing/widget tests and backend enforcement tests. |

The Flutter app uses Riverpod/hooks for state, GoRouter for navigation, Dio for API calls and typed sessions with secure storage. PocketBase runs on the backend; there is no global client/token mirror. Dependency and toolchain declarations live in `pubspec.yaml` / `pubspec.lock` and `api/go.mod` / `api/go.sum`.

Edit source directly and keep related behavior within its feature. Avoid registries, configurable workflows and mandatory layers. The main flow is Introduction → BankID identity → Consent → Home checklist → Done. Home combines questionnaire discovery/completion and step upload; guardian approval is a conditional prerequisite. Questionnaires use one route with vertical pages; settings are presentation-only. Read the customization guide before changing completion, storage or authorization behavior.

## Current behavior to preserve when adapting the template

- One backend serves one study. Collections cover users, authentication events, consent acceptances, guardian requests/approvals, consent texts, answers, uploads, and questionnaire definitions; see the architecture guide for relationships.
- Baseline migrations leave questionnaire content empty. Application-specific seed migrations are added when adapting the template; shared synthetic questionnaire fixtures are loaded only by tests.
- The temporary, owner-requested Test login creates a real random account with `testLogin: true` and no personal number, then requires normal explicit consent and upload checks. It has no guardian requirement and does not create BankID evidence; see `docs/app-review-login.md`.
- KontoAPI authenticates the participant and grants a restricted session before consent review. Explicit in-app acceptance records the exact document/version; authentication alone never creates consent. Consent and withdrawal state derive from acceptance records.
- Derive participant age and age-based consent/guardian requirements on the backend from the verified KontoAPI authentication result's personal number, applying an optional role-specific `test_identity_mappings` override when one matches. Unmapped identities use their real number; guardians never require a mapping. Do not add an age, date-of-birth or "under 15/18" question to establish the participant's age group. The app follows the backend's verified participation state. If age-specific text must be selected before acceptance, follow the identity/document sequencing guidance in [the workflow](docs/workflow.md#age-and-consent-routing).
- For this scoliosis study, participants under 15 need the selected one or two guardian approvals, each explicitly recorded after guardian authentication, before uploading. The backend enforces consent as well as session authorization.
- Step data is read from Apple Health, previewed locally, and uploaded in compressed chunks linked to the authenticated user.
- Pending BankID attempts live in process memory, so the backend runs as one replica and restarts interrupt pending attempts. Persisted authentication/consent records and users survive.
- Existing encrypted evidence depends on the original study keyring. Retain it with any retained data. The KontoAPI schema replacement requires a fresh database; legacy signature data is not migrated.

## Adding application-specific context

Application creators place source material in `context/`, such as an ethical approval, questionnaire specification, or study requirements. These files do not need to be Markdown. Read the relevant files when adapting the template, preserve the supplied source material, and distinguish approved requirements from examples, open questions, and test material.

The template developers maintain `docs/` for reusable technical documentation. Add or update those guides when the template's setup or implementation changes.

Useful context includes the application's purpose and scope, participant groups, approved study/consent/privacy text, contacts, branding and app identifiers, required screens and flows, Health data types and collection periods, questionnaire sources, deployment environments, and acceptance criteria. Record decisions and unresolved requirements so future sessions can use them without reconstructing the conversation.

Apply context to `lib/study/`, `lib/app/environment.dart`, the relevant features, platform metadata/permissions, consent records, questionnaire migrations and deployment files. Keep the workflow guide current when setup changes. Do not invent questionnaire choices, limits or behavior absent from source material; follow [docs/questionnaire-data.md](docs/questionnaire-data.md).

## Working and verification

- On Windows, use PowerShell, `rg` for searches, and `Get-Content` for reads. Use `apply_patch` for manual file edits.
- Inspect nearby code, keep changes scoped, and preserve existing user changes. Do not inspect secrets or local `.env` files; consult the documented configuration interface and `api/.env.example` as needed.
- From the repository root, install Flutter dependencies with `flutter pub get`. For Flutter changes, run `flutter analyze` and the relevant tests; the documented BankID suite is `flutter test test/bankid`.
- From `api/`, build with `go build -o app .` and run backend checks with `go test ./...`.
- For Python helper changes, use `python -m py_compile <changed-files>` for a syntax check.
- When adapting study branding, use image generation when available, then run `scripts/prepare-app-icons.py` and its `--check` mode following [the icon guide](docs/app-icons.md). Include the source, 1024px master and complete Xcode icon set in the study changes.
- Verify BankID handoff and HealthKit permissions on a physical iPhone before participant use. Report any checks that could not run and what remains unverified.
- For integrated changes, run the complete `flutter test` suite, `flutter build apk --release`, and `flutter build ios --simulator`. Keep [manual review](docs/manual-review.md) current.
- Finish every study-app adaptation with a freshly generated and visually reviewed `app_report.html`. Follow [the report guide](docs/app-report.md), use `--study` to reject template fallback content, cover every app screen/overlay and enabled questionnaire question, and link the report in the final response. Update preview cases alongside new UI. Do not claim complete coverage when required captures or checks failed, and report device-dependent checks separately.
