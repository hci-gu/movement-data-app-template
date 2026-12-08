# Building a new study app

1. Start a fresh application and database from the template. Read the source files in `context/`. Use the app name when it is evident. If the name is unclear, ask the owner for it and wait before generating artwork or implementing the app.
2. Generate the study icon as the first design asset. Follow the [icon guide](app-icons.md) to install and check it. Sample the icon's background and primary motif colors from the final opaque master. Compare each with the default scaffold background (`#F7FAFC`) using the sRGB relative-luminance contrast ratio. Use the higher-contrast candidate as the main app color in `lib/ui/theme.dart`. Check button labels against their fill and preserve readable text and semantic error/success colors. Follow the [design guidelines](design-guidelines.md).
3. Initialize the private profiles with `python scripts/study-profile.py init`. Fill the chosen root file, `.env.local`, `.env.test`, or `.env.prod`, using the corresponding example in `deploy/profiles/`. Use a separate database and evidence keyring for each environment. Enter the Go API origin in `API_BASE_URL`, the reachable HTTPS guardian-page origin in `BANKID_PUBLIC_URL`, and the institutional KontoAPI endpoints and credentials in their named fields. Use a reachable LAN address or tunnel for a physical phone. Configure trusted proxies only for your ingress. Filled profiles stay out of version control.
4. Choose localhost, test or prod for the application deployment. All three use real production BankID through KontoAPI. The owner may deploy straight to production. Start the selected Go service with `python scripts/study-profile.py api local` and the Flutter client with `python scripts/study-profile.py app local`, substituting the desired profile. The API command binds loopback for local operation. In a deployment, inject the server variables, mount the keyring and persistent database, and expose the service through HTTPS. The app receives only its public API URL.
5. Use KontoAPI for BankID identification. In feature requests, “sign”, “verify”, “verification” and “identification” refer to the same identity step. Request the verified name and personal number and derive age on the server. After identification, display the applicable consent text and record the participant's explicit acceptance in the app. Guardians verify their own identity and accept in the guardian browser flow when required. Keep identity evidence, the accepted document version, and withdrawal records distinct.
6. Extract approved consent, preserve its wording and source reference, and publish an immutable version to the intended PocketBase database. Verify the document shown after login and its receipt. Keep draft wording in owner review until approved. Seed questionnaires using the [questionnaire guide](questionnaire-data.md), and verify the resulting definitions. Implement study-specific data collection and copy from the supplied material.
7. Run `flutter analyze` and `flutter test` from the root and `go test ./...` from `api/` on every development platform. Use fake health readers for widget tests. iOS is the primary participant platform. Where Xcode is supported, build for the iOS simulator and run iOS diagnostics. Omit those checks elsewhere and record that fact. Verify real BankID handoff and HealthKit on a physical iPhone before enrolling participants. Where Android tooling is available, exercise navigation, forms and consent widgets using the Android target platform. Skip native step collection and HealthKit checks on Android.
8. Generate and visually review the [app report](app-report.md) with the study's actual definitions, approved participant copy and captures across the enabled screens. Record automated checks, available platform checks and physical-device results separately.

## Delivery readiness

Treat a study adaptation as an app intended for deployment and testing against
the configured backend. Complete consent publication, BankID configuration and
the supported participant flow. Final participant screens must contain zero
unfinished placeholders: replace template names, contacts, icons and permission
copy; supply approved consent and source-backed questionnaire content.

Do not add “study not open yet”, “coming soon”, draft banners, fake success,
inactive registration or similar workarounds because inputs or setup are missing.
Keep unresolved requirements and newly drafted text in developer/owner review
documents. Resolve them with the supplied sources or study owner; if they remain
unresolved, report the precise delivery blocker and do not claim production
readiness. Do not invent approval or bypass consent/security enforcement.

Actual network/BankID failures still need clear participant-facing error and retry
states. Availability restrictions must come from an explicit study requirement
and real state, never an agent's assumption about readiness.

The report's `--study` mode rejects template source content, known default study
copy, example contacts and explicit draft markers. It does not establish ethical
approval, recognize all unfinished wording or verify a live backend. Review all
copy and assets, verify `/api/consent/current` and a complete authentication and explicit acceptance flow against
the intended environment, and record physical-device results separately.

## Publish study consent

Find the relevant consent text in `context/`, including attachments to ethics
applications, participant information and any guardian material. Read the actual
documents; filenames and the template's example text are insufficient. Preserve
the source wording and record which file, section/pages and version it came from.
Check that the text covers the intended consent audience and data collection.
The template currently publishes one consent document used by its acceptance flow;
if the study requires distinct participant/guardian texts or a different consent
process, adapt that flow before use.

Follow [Age and consent routing](#age-and-consent-routing) when adapting these
audiences; age comes from BankID, without a participant age-group selector.

Extract the agreed consent into a UTF-8 text file, for example
`deploy/consent/study-consent.txt`. Check extraction for missing paragraphs,
broken characters and lost headings. If approved wording is missing or conflicting,
ask the study owner to resolve it; clearly label newly drafted text in owner-review
documents and keep it out of participant-facing screens until resolved.
`deploy/test-consent.txt` is for technical testing only and must not become the
study's research consent.

Publish the agreed text to the **database actually used by the app's backend**.
From `api/`, after configuring that environment, use:

```sh
go build -o app .
./app bankid publish-consent \
  --file ../deploy/consent/study-consent.txt \
  --version study-consent-v1 \
  --title 'Study consent' \
  --dir=./pb_data
```

Replace the file, version, title and data directory with the study's actual values.
For a deployed backend, copy the file and run the command in that deployment with
its persistent data directory; see [BankID setup](bankid-testing.md) for the
deployment command pattern. Publishing into a temporary or unrelated local
database does not configure the app's backend.

The command creates the immutable `consent_texts` record, computes its
`documentHash`, sets `current: true`, and retires the previous current version.
Never hand-edit a published text or its hash. Use a new version when wording
changes; existing participants must accept the new version before further uploads.

Verify all of the following before calling consent setup complete:

- PocketBase contains the intended `version`, `title`, full `text` and
  `documentHash`, with exactly one current consent record.
- Authenticated `GET /api/consent/current` on the app's configured `API_BASE_URL`
  returns that same document.
- A tester identifies through KontoAPI using real BankID and then sees the full consent.
  An explicit acceptance produces a receipt for that version. Authentication alone
  must leave study tasks blocked.

Record the published version and environment. If publication or authentication/acceptance could
not be performed, state exactly what remains; a prepared file or command is not
evidence that PocketBase was populated.

## Age and consent routing

When the provider supports only real BankID, use the isolated
[test-persona workflow](test-identities.md). It requires a simulation backend
build and a fresh database; normal deployments keep verified BankID identities.

Determine participant age on the backend from the personal number in the
successful KontoAPI authentication result (`personalNumber:givenName:surname`).
Use that identity to apply the study's age thresholds and guardian requirements.
Do not ask participants whether they are under 15, under 18, or in another age
group, or ask for their birth date to establish those facts. The app follows the
backend's verified consent/guardian state; a client-supplied age or toggle must
never determine access.

The template already does this for its under-18 guardian requirement. Adapt the
threshold to the study requirements in `context/` when needed, keeping the
decision on the backend. Verify identities on both sides of the threshold and
on the relevant birthday.

For a new participant, verified age becomes available when BankID completes.
The template then presents its shared consent document for explicit acceptance.
If a study requires age-specific participant or guardian texts, select them using
that verified identity and adapt the shared-document model before use. Keep the
acceptance tied to the exact displayed text and version. KontoAPI authentication
does not sign that text or create consent by itself.

## Study app icon

When an agent has access to image generation tools, use them to create a custom
icon that fits the study's subject, participants and supplied branding in
`context/`. Save the selected original as `assets/icon/source.png`, at least
1024 pixels on each side. Use a clear motif, an opaque background and square
corners; keep important content away from the system's mask. If generation is
unavailable, use final supplied study artwork. Missing artwork is an unresolved
delivery requirement; do not call a study app with a placeholder icon complete.

Follow [App icon generation and installation](app-icons.md) for Apple's current
requirements, prompt guidance, dependencies, supported inputs and verification.
With Python 3.11+ and the icon dependency environment prepared, run:

```sh
build/icon-tools/bin/python scripts/prepare-app-icons.py assets/icon/source.png --theme-colors "$ICON_BACKGROUND" "$ICON_PRIMARY"
build/icon-tools/bin/python scripts/prepare-app-icons.py --check
```

The helper saves the exact 1024 × 1024 RGB/sRGB master at
`assets/icon/app-icon-1024.png`, generates 13 PNGs for all 19 iPhone/iPad/App Store
entries, installs them into `ios/Runner/Assets.xcassets/AppIcon.appiconset/`, and
updates `Contents.json`. It verifies dimensions, alpha removal, matching artwork
and the project's `AppIcon` build setting. Cropping and flattening transparent
artwork require explicit options described in the guide.

Inspect the master and small exports, build iOS, and inspect the installed icon.
The App Store icon travels with the signed app build; validate the archive before
upload. This helper prepares assets and does not publish the app. Also replace
Android/web icon assets if those platforms are included in the study app.
