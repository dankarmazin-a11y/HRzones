# HR Zones – plan to the beta (owner, 2026-11-22)

**Feature freeze until the beta.** Only bugs and the items below get built. New ideas go to
"Later" and wait until after the beta. One list: Claude updates this file on every merge.
Dates are targets; the owner's testing time sets the pace. Weekly status: Sunday evening (Israel time).

The old list (A1–A4, B5–B11, D12–D15) is all done – see git history before 2026-11-22.

## Week 1 – Freeze and test (23–29 Nov)
- [x] Finish the current fix round (crash + card layout, 22 Nov – PR #92)
- [ ] Owner: phone check (`docs/PHONE_CHECK.md`) on the iPhone → bugs into "Bugs found" below
- [ ] Owner: phone check on the Galaxy S10e (Android step 8) → bugs into "Bugs found"
- [ ] Owner: first test with a **real Bluetooth heart-rate strap** (the core promise, never tested on hardware)
- [ ] Button style check (old D16): mockup of every button side by side, then fix the odd ones out
- [ ] Fix the bugs found (one theme per PR)

## Week 2 – Fix round 2 + finish Android (30 Nov–6 Dec)
- [ ] Fix round 2 from the owner's list
- [ ] Android step 9: signed release build (AAB) in CI, upload key as a GitHub secret (owner creates it with Claude's steps)
- [ ] Map key: owner adds the `STADIA_KEY` secret if it isn't there yet; check that the Android build uses it too
- [ ] Close the "Phase 5 – Android" chat once step 9 is merged

## Week 3 – Beta prep (7–13 Dec)
- [ ] Owner: buy the **Apple Developer** account ($99/yr, individual) and the **Google Play Console** account ($25), early in the week – ID checks take days
- [ ] Privacy policy page (simple, e.g. on GitHub Pages: no accounts, data stays on the phone, what location/Bluetooth/motion/health are used for)
- [ ] CI: signed build → TestFlight upload (App Store Connect API key as a GitHub secret, never in the repo)
- [ ] HealthKit live heart rate (AirPods Pro / Apple Watch) – needs the paid account
- [ ] Review notes ready (`docs/APP_REVIEW_NOTES.md` checklist)

## Week 4 – Small beta, 3–5 close friends (14–20 Dec)
- [ ] TestFlight internal/external link + Google Play internal testing
- [ ] Fix what they find

## From ~21 Dec – Wider beta, 20–50 testers (Jan–Feb)
- [ ] TestFlight public link + Google Play closed testing (≥ 12 testers for 14 days unlocks production)
- [ ] Gate: > 40 % of testers still training after 4 weeks
- [ ] Then decide: public release + pricing (free with 3 templates / Pro ~$4 a month)

## Bugs found (owner reports – newest first)
- [x] 11 Dec: lock card kept the first exercise's name while the workout moved on (a right-side set there was left unticked) – the card now follows the set ticked last.
- [x] 29 Nov: lock card kept "Rest" + Skip and counted up after the rest; card messy on the always-on display; the timer line jumped oddly on ±15 s; **a Skip on every timer** (owner asked for it now – moved up from Later) – PR #98. Card log in Settings › Lock screen + Report a problem to see what reached the phone.
- [x] 26 Nov: run voice lowered / stopped / raised the music; lock-card countdown froze at 0:00 and filled the card; no card on cardio – fixed in PR #95 (iPhone) and #94 (Android). **Waiting for the owner's next run to confirm.**
- [x] 22 Nov: typing 1000000 kg crashed the app; Next/Done not full width; lock card cut off; no card on a run (reason now shown) – PR #92

## Later (after the beta – not built during the freeze)
- **Guided supersets (owner, 29 Dec):** today a superset only skips the rest between the linked exercises and adds a coloured border (`_complete` in `workout_session.dart`, `toggleSupersetWithNext`). Idea: guide the order A1 → B1 → A2 → B2 …: after ticking a set, scroll to / highlight the partner exercise's next set, and have the lock card show that set (`currentSet` in `workout_live_card.dart` follows superset order).
- Galaxy Watch app (`docs/WATCH.md` §A)
- Apple Watch app (`docs/WATCH.md` §B)
- Cloud sync / automatic backup
- Hebrew / right-to-left
- Payments (Apple In-App Purchase + Google Play Billing, Pro plan)
- Split the two big workout files (`docs/REVIEW.md` move 4) – unless a bug fix needs it sooner
- Android daily steps via Health Connect
- Apple Maps / Google Maps instead of Stadia
- Cycling part 5: notice a ride in the background (off by default, needs "Always" location)
- New ideas from the owner go here
