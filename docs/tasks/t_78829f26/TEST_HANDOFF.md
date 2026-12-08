# TEST_HANDOFF t_78829f26 (T13 fix round 1)

Base: e5f0b258edc43ee8b25b16213860db2404407dfa. No new tests; suite count unchanged (301 tests, 0 failures on CI).

Verify with `git diff e5f0b25 <head>`:
1. `AXWindowSystem.liveWindow(_:)` calls `AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)` before the first (position) read.
2. The app-element call in `windows(of:)` is kept; no system-wide element timeout anywhere (`grep -n SetMessagingTimeout Sources`: two calls).
3. Doc comment on `messagingTimeout` says per message, app element and every registered window element, not a bound on the whole capture.
4. `docs/OWNER_GUIDE.md` section I: per-request 1 s limit, not a deadline for `save`; steps 18-20 test a fully frozen app (first request, window list, times out, saved with no windows); "more than about 10 s" kept.
5. Green `ci` on the exact final head (0 failures, install smoke, export check). `gh pr view 15 --json headRefOid` equals the head.
Live behaviour is unverified (owner checklist). Evidence goes in docs/tasks/t_78829f26/tester/.
