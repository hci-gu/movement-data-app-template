# Temporary App Review login

**Test login** is available on the introduction and initial BankID screen.
It creates a real PocketBase user with a random ID, `testLogin: true`, and no
personal number. No BankID app, password or identity mapping is needed.

## Reviewer steps

1. Tap **Test login** (scroll down on a small screen).
2. Read and explicitly accept the displayed study consent.
3. Answer the treatment questionnaire using test answers. Treatment type and a
   matching date in 2020–2027, no later than today, are required for Health access.
4. Allow Apple Health read permissions, review available measurements, and
   explicitly upload. This uses actual device data; login inserts no measurements.
   With no available data or permission, the normal empty state appears.
5. View the receipt or sign out from the menu. Another login after sign-out creates
   a different account. An unexpired saved session survives an app restart.

Answers and uploads are linked to the random user ID. Test accounts consent
independently, without guardians. Their gender category is unknown, so the
female-only question is not shown. Normal consent, treatment windows, upload
validation, receipts, withdrawal and account isolation apply.

## Implementation and verification

`POST /api/test-login` accepts a securely generated 32-byte base64url
`clientSecret`. Retries reuse that secret and transactionally return the same
account. A fresh login creates a new account; the client cannot select an existing
user or personal number. Enrollment throttling applies.

The ordinary nonrefreshable two-hour session is stored in secure storage.
Encrypted authentication evidence is marked `provider: testLogin` and bound to
the account ID and token key. No KontoAPI result is fabricated. Logout, withdrawal
and expiry prevent replay of the original secret. Researchers can identify test
data through its user's `testLogin` marker, which is server-owned.

The owner reversed the removal on 2026-11-17. Migration
`1794910000_restore_test_login.go` restores support for accounts without personal
numbers even if the removal migration already ran. Existing records and keyrings
are preserved. There is no simulation mode or runtime flag; real BankID and
optional role-specific identity mappings continue as before.

Use `deploy/flutter-test.json` for the HTTPS test backend and follow
[Xcode archive preparation](workflow.md#archive-in-xcode-after-a-version-bump-or-clean).
The last backend deployed in this session was `0.0.8-scolios-test`, which already
supports this login. The removal was not deployed by the agent. Future builds
use `0.0.10-scolios-test`; deployment remains the owner's task. If a removal build
was deployed separately, the restored backend must be deployed too.

`api/test_login_test.go` exercises real database accounts, consent, answers,
compressed upload, isolation and revocation. Flutter tests cover the public
gateway, duplicate taps/retries, expiry, late responses and consent navigation.
Physical-device HealthKit and App Store submission are separate checks.

## Later removal

Remove the button, controller and backend endpoint together, then remove server
acceptance of test authentication and update previews/tests. Retain historical
records and the original evidence keyring. Do not alter identity mappings to
disable this entry point.
