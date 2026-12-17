# Manual review of the restructured app

For movement sharing, check the limited step-history notice on an iPhone using
an iOS 27 SDK build. Confirm that cancelling does not upload, that access can be
changed and checked again, and that accepting shares available six-measure data
when the minimum history check passes. Older SDK builds cannot detect limited step history; no notice does not
establish full Health access.
Also grant only 30 days of history: verify the insufficient-history message is
visible immediately and upload is blocked, then expand access and check again.

Follow [optional test identities](test-identities.md). Test normal unmapped login,
a mapped child inviting an unmapped real guardian, an optional mapped guardian,
and two approvals combining both. Verify wrong-identity rejection, mapping edits
and deletion, and invalidation of sessions/approvals tied to a previous mapping.
These physical-device checks remain separate from automated provider fixtures.

Run against the backend containing your questionnaire definitions:

```sh
flutter run --dart-define-from-file=deploy/flutter-local.json
```

The local default is `http://127.0.0.1:8091`. KontoAPI requires a manual return from BankID; see [BankID testing](bankid-testing.md).

- [ ] Start at the introduction and enter a Swedish personal number. Verify the 15th-birthday boundary, a mismatching BankID, one guardian, and two guardians opening separate links on their phones.
- [ ] Confirm the child can decline after both guardians accept. Verify the questionnaire stays locked until the child accepts. Log out, return with one linked guardian and check that the same questionnaire response is shown. Repeat after two hours and check rejection for an unrelated guardian.
- [ ] Apply [design and copy guidelines](design-guidelines.md): introduction artwork is centered in its size constraint; study, consent and checklist titles sit in a distinct navigation bar with a visible bottom separator before scrolling. Copy is factual and source-backed, without invented slogans or duplicated checklist headings.
- [ ] Final study copy, contacts, assets and consent contain no unfinished placeholders. There are no invented “not open yet”, draft or coming-soon notices and no inactive enrollment workaround. Resolve missing inputs/configuration as delivery requirements; verify authentication and consent acceptance against the intended backend. Genuine runtime failures retain useful retry actions.
- [ ] Generate/install the study icon using [the icon guide](app-icons.md), run `prepare-app-icons.py --check`, inspect the small exports and installed Home Screen icon, and verify the App Store icon in the release archive before upload.
- [ ] Tap **Test login** without BankID: a new random database account opens consent, explicit acceptance opens the checklist, and questionnaire answers/uploads retain that account ID. Relaunch preserves its valid session; signing out then choosing Test login creates a different account. Check loading, offline retry and truthful test-account consent copy. See [reviewer login](app-review-login.md).
- [ ] Authenticate with BankID, return manually, review the displayed consent and explicitly accept it. Confirm that home opens only after acceptance. Also try QR authentication and cancel/retry.
- [ ] Pending, QR, expired, cancelled and accepted BankID states center their entire content/action group below the navigation bar. Cancel request is the only cancellation action; no Start over appears. QR renewal and consent-review retry work, and retry requires reviewing consent again. Short Done and guardian browser states are centered too.
- [ ] Enrollment has no self-reported age-group toggle or birth-date question for routing. BankID test identities below, at and above the study's age threshold receive the backend-derived consent/guardian requirements. Any age-specific document is selected using verified identity and matches the text actually accepted.
- [ ] Relaunch during BankID: enrollment resumes and verifies status; a link alone grants nothing.
- [ ] Home lists each questionnaire directly beside step upload. No forms is valid after successful discovery; discovery errors show Retry and disable Finish.
- [ ] For a guardian participant, tasks and questionnaire deep links are blocked. Generate guardian links, authenticate each guardian and explicitly approve, refresh or resume, and confirm tasks unlock only after all selected approvals.
- [ ] Guardian approval and comparable cards/sheets have at least 16 logical pixels between explanatory text and their action buttons.
- [ ] Answer a question: after 0.5 seconds without another edit, a valid nonempty answer advances to the next visible question. Choice taps and confirmed dates advance; opening/cancelling the picker, cleared answers and invalid numbers do not. Typing another character restarts the delay. The last answer never submits automatically.
- [ ] Swipe questions vertically and use Previous/Next to skip or revisit questions. Manual navigation, touching another control, leaving the form and backgrounding the app cancel pending automatic navigation. Saved responses never advance by themselves.
- [ ] Short question content is vertically centered; long content scrolls within its page. Tap empty space at both ends of date/choice rows to check the full-width hit area. Check large text, keyboard, VoiceOver/TalkBack and reduced motion.
- [ ] At 320 logical pixels wide and 2× text size, inspect introduction, consent, every BankID state, checklist, guardian sheet and Done. No clipped text or horizontal overflow; final actions and long-document endings remain reachable. Also check safe areas, navigation and keyboard on a physical iPhone.
- [ ] Fill a conditional answer, change its parent and confirm hidden answers disappear and progress updates. Check that the sex-specific question uses the patient's number for both enrollment paths.
- [ ] Only the final page offers Submit. Invalid supplied answers return to their page. Network failure preserves draft/page for retry. Leaving a dirty form prompts; Previous does not.
- [ ] Confirmed submission returns home. Completed rows open saved responses read-only.
- [ ] On a physical device, allow/deny health permission, check empty data, preview details, explicitly upload, interrupt and retry. Only full success completes the task. Home itself never requests health access.
- [ ] Complete the questionnaire then movement upload. Attempting Health collection without saved treatment type/date must fail before native permissions or data access. Finish remains disabled until all tasks are confirmed.
- [ ] Finish opens Done. Review returns home without a redirect loop; relaunch also opens home with scoped step completion restored.
- [ ] Open information, receipt and sign-out from home and Done. Withdrawal signs out only after confirmed success.
- [ ] An unavailable receipt centers both its message text and Retry action. Support and privacy email addresses are underlined links that open the mail app with the correct recipient.
- [ ] Sign out during a slow read/request/upload and use another test participant. No old draft, result or completion marker may appear.
- [ ] Generate `app_report.html` using [the report guide](app-report.md) after the last UI change. Review every image and long-content continuation, including all questionnaire branches, saved answers, sheets/dialogs and guardian browser pages. Test search, image enlargement and offline opening; include the report in the final delivery.
- [ ] Report headings are outside screenshot frames with a clear margin. Rounded borders/shadows belong only to screenshots, including continuations. No route labels or case-ID footers resemble app UI.

Use test identities/data. Actual BankID handoff, guardian authentication and approval and native health
checks require device interaction; automated fake gateways do not substitute for
them. The generated app report records automated verification results; record
physical-device results separately and keep remaining checks explicit.

## Scoliosis adaptation device checks

Automated verification and screenshot coverage are recorded in the current
`app_report.html`. The following checks require a physical iPhone and remain
unverified by this rebuild:

- Complete test BankID authentication, manual return and explicit consent acceptance, and
  verify the receipt against local consent `scoliosis-kontoapi-v1`.
- Check participants immediately below/at age 15 and all one/two-guardian paths.
  Confirm that a child can decline and withdraw regardless of guardian approval.
- Grant/deny each of the six Health permissions; inspect missing metrics and
  actual fractional percentages, including phone/watch sources.
- Check treatment-anchored date boundaries, preview, interrupted upload, retry,
  logout isolation and the final receipt/checklist on a real device.
- Check Swedish navigation, keyboard, safe areas, Dynamic Type and the installed
  icon. Confirm mail links open the displayed recipients.

Resolve the consent and production conditions in [the study notes](scoliosis-study.md)
before recruitment. Android is a build check, not a supported collection device.

The 2026-10-26 rebuild passed all automated checks and visual review recorded in
[the study verification notes](scoliosis-study.md#verification). Simulator
installation and launch were verified. Interactive Simulator automation was
unavailable because the computer-use tool did not approve access to Simulator;
this is separate from filesystem access.
