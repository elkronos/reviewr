# Milestone bug sweeps

Start a dated entry for each milestone, including a milestone that ends in an offline prototype. Section 6 of the [development plan](PLAN.md#6-regression-protection-for-every-code-change) defines the checks and what blocks progress. Preserve the exact tested commit and case results with the local check records.

## 26 December 2026 · Milestone 4 · Offline review controls

**Scope.** The starting point was `dcb7756`, version 0.0.1.9003. The sweep covered the new controls and the earlier reader, recovery and coding replay paths they share. The corrected build is 0.0.1.9004. The three earlier milestones share this retrospective check. They did not have separate recorded sweeps.

**Where the cases came from.** Reviewed the 116 entries in the [harnessr error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv), the [correctness review](../../harnessr/_plan/analysis/ERROR-REVIEW.md), the earlier [reader tests](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py) and RV01 through RV24. Screened the 534-row historical index by area. The register includes refuted leads and scope limits. Its entries informed the reviewr scenarios below. The full harnessr suite and historical experiments were outside this application check.

| Scenario and precedent | Observed on the starting build | Required outcome and regression test |
|---|---|---|
| Misplaced database, earlier reader project isolation | Two projects using the same sample papers could show the other project's decisions and replace the current JSONL snapshot. | Check ownership before opening, publishing or restoring. A legitimate restored copy acquires its own identity. RV25 and RV13. |
| Stale evidence, E01, E08, E19, E46 and E61 | A working session still displayed changed extracted text, or accepted a review after a draft file changed. | Check the relevant step receipts when using a page or saving. Reject changes even at the same file size and modification time. RV26, RV05 and RV14. |
| Imported coding outcomes, E09, E77 and E89 to E91 | A previous verdict, planned count or earlier application flag could fill a missing field because R partially matched the name. | Read exact keys. Unknown values stay unknown. A missing required status stops import. RV27 and RV18. |
| Incomplete storage, earlier reader missing database check | Initializing an empty or unrelated database could replace a good export with an empty snapshot. | Refuse initialization and preserve the export. RV28 and RV04. |
| Paper identity, E32 and E54 | A decision using another paper's valid digest could be shown as verified. | Match the hash to the specific item and source index. Refuse inconsistent history. RV30. |
| Rapid navigation | Selecting a second citation and immediately reselecting the first left the second open. | Cancel superseded page and source requests. Exercise both sequences in the [browser walkthrough](../dev/smoke.mjs). |
| Missing tests, E14 and E21 | A simulated result log kept the same green total after omitting RV29 and adding its count to RV30. | Check the [case list](../dev/required-cases.txt) against individual results. Reject missing, duplicated, unregistered, skipped, empty, relocated or shortened cases. |

**Verification.** All 24 prior cases kept their 311 passing assertions. Running [RV25 through RV30](../tests/testthat/test-sweep.R) on the starting code gave 29 failing assertions in five cases. The no-match control RV29 already passed and retained all three unresolved sources. The corrected build passed all 352 assertions across 30 cases. The browser exercised page and source races, two-window conflicts, ZIP downloads and an independent reader. Existing cost and recovery cases include an interrupted worker, a pending cost across restart and a duplicate request. Test data was fictional. No live provider was used.

**Limits and next step.** This check used the local macOS, Chrome, R and harnessr combination. Large-library performance, other platforms, a human walkthrough and live provider behavior remain untested. The owner walkthrough and provider decisions in [section 9](PLAN.md#9-delivery-sequence-and-acceptance) remain open. A separate sweep is due after the next milestone, before advancing again.

## 26 December 2026 · Gate 4 extension · Larger local imports

**Sweep pending.** Review the saved paper list, archive paths, identity, limits, failure recovery and browser state on the completed candidate. Compare RV01 through RV30 with the previous milestone. RV06 and RV24 now test the revised input boundaries. RV24 still checks all six original files. RV31 through RV33 add separate import, multi-digit restore and invalid input cases.
