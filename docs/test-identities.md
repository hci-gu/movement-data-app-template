# Optional test identities with real BankID

Authenticate with real BankID as usual. After KontoAPI verifies the identity,
the backend checks `test_identity_mappings` for an applicable override. A match
replaces the personal number used by the study's age, gender, consent and
guardian rules. Without a match, the verified real number is used unchanged.
There is one normal backend build and no deployment mode or enable switch.

The original KontoAPI response stays encrypted and unchanged. When an override
is applied, its mapping ID, role, effective number and revision are recorded
alongside that response.

## Manage overrides in PocketBase

Open the API's `/_/` administration page as a superuser, then open
**test_identity_mappings** and create a record:

| Field | Value |
| --- | --- |
| `realPersonalNumber` | The person who will authenticate with BankID. |
| `testPersonalNumber` | The replacement identity whose age and gender you want to test. |
| `role` | `participant` for app login, or `guardian` for an optional guardian override. |

Numbers accept `YYYYMMDDXXXX` or `YYYYMMDD-XXXX`; surrounding whitespace and
the hyphen are removed when saving. Dates must be valid and not in the future.
Leave `id` empty. No restart, rebuild or private JSON configuration is needed.

Only superusers can read or change mappings. One real person can have one
participant mapping and multiple guardian mappings. Replacement numbers must
be distinct and cannot equal a real number already used in the mapping
collection. No real personal numbers are seeded in Git.

Each save creates a new revision. Sessions, consent and guardian approvals tied
to the old mapping stop authorizing requests. Sign in again after changing a
participant mapping; the new revision starts fresh participant progress, consent
and guardian invitations. Old records remain as history. Editing a guardian
mapping requires that guardian to authenticate and explicitly approve again.
Deleting a mapping restores normal use of the real identity on the next login.
An existing real participant's records are reused when returning to that identity.

## Guardians: real numbers work directly

A mapped child can invite an adult using the adult's **real personal number**.
No guardian mapping is required. The adult authenticates with their real BankID
and explicitly approves consent.

You can also use your own real number as guardian while your participant mapping
represents a child. The participant override applies only to app login.

To test with a fictional guardian, optionally add a `guardian` mapping and
enter its **testPersonalNumber** in the invitation. The person identified by
`realPersonalNumber` then authenticates with their real BankID. The backend
selects the guardian mapping matching that invitation. The same person can have
several guardian mappings and can still accept invitations to their real number.

Real and mapped guardians can be combined when testing two approvals. Wrong
identities and under-18 guardians are rejected; all selected guardians must
explicitly approve before the participant can upload.

## Age cases

The app accepts any age. Below **15**, enter the child's number and invite every
legal guardian. From **15**, enter the expected participant identity and use
participant BankID. Guardians must be **18+**.
These dates assume 2026-11-10; adjust them as the calendar advances.

| Scenario | Test birth date |
| --- | --- |
| Younger child, guardian required | 2017-11-10 |
| Guardian required | 2012-11-10 |
| Just old enough to consent independently | 2011-11-10 |
| Age 18 | 2008-11-10 |
| Age 30 | 1996-11-10 |
| Above 30, self-consent | 1995-11-10 |

Generate a checksum-correct fixture with the ordinary binary:

```sh
cd api
go build -o app .
STUDY_SKIP_DOTENV=1 ./app test-identity identity --birth-date 2012-11-10
```

These are fictional fixtures, not nationally reserved identities. BankID always
authenticates the real person; the replacement number is never sent to KontoAPI.

## Run and deploy

```sh
bash scripts/run-scoliosis-local.sh --prepare-only
bash scripts/run-scoliosis-local.sh
flutter run --dart-define-from-file=deploy/flutter-local.json
```

Local preparation uses `api/.local/scoliosis-kontoapi/`. Running needs the
documented KontoAPI credentials and GU VPN; guardian invitations also need
`--public-url`. Retain each database's original evidence keyring.

The remote test environment uses the normal `deploy/` manifest. See
[deployment](test-deployment.md) for its existing storage/keyring and rollout
commands. Manage mappings at `https://movement-api.test.appadem.in/_/`.

The upgrade migration preserves mappings, participant IDs, revision values and
encrypted evidence. Legacy field names are read only for migration/evidence
compatibility; they no longer enable or restrict any deployment behavior.

## Verification

Run `go test ./...` and `go test -race ./...` from `api/`. Coverage includes
empty mappings, unmapped real participants, mapped children with real guardians,
optional mapped guardians, one/two approvals, wrong identities, age boundaries,
mapping edits/deletion, private collection rules and retained legacy evidence.
The full app report covers the ordinary participant and guardian screens.

Complete the [physical-device checklist](manual-review.md) with real BankID and
HealthKit. Provider fixtures do not verify the physical handoff.
