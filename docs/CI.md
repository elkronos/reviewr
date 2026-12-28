# Application checks

[Full application checks](../.github/workflows/application.yml) runs on pushes to main, pull requests targeting main, merge queue checks and manual requests. Each run uses one Mac because the patch checker needs the macOS restricted runner. The [Pages workflow](../.github/workflows/pages.yml) checks and publishes the public examples independently.

## When GitHub loses a runner

The first attempt uses an Intel Mac because the Apple silicon pool often has no machine free, and GitHub marks a job that never starts as failed. Retries alternate between the [standard Apple silicon and Intel Mac pools](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). The job has two hours to finish. A separate [recovery workflow](../.github/workflows/recover-application.yml) reads GitHub metadata on Ubuntu without checking out project code. It asks GitHub to rerun the same revision when GitHub reports that no Mac picked up the job or that the runner disconnected. It can recover a job-level timeout once. A scheduled check looks for missed events on the latest push to main. Recovery stops after five total attempts.

An application failure or a manual cancellation stays visible. Recovery checks that the branch or pull request is still current and that a new attempt has not already started. Only a complete application pass counts. CI archives record the architecture they were tested on. Release installers still require native Apple silicon.

## What a pass means

The job checks the event revision. Pull requests and merge queues must supply a comparison commit. A push uses the previous tip when one exists. Manual runs and new branches still have the fixed baseline. The job gets public sources and R binaries during setup. It checks that every required third-party package resolves inside the staged library. Both [pinned harnessr revisions](../dev/ci/engines.txt) build from Git objects into fresh libraries. The application tests use scripted replies, disposable homes, loopback servers and fictional projects. No provider credentials are needed.

The job builds one archive. Both installations must finish the [offline suite](../dev/check.sh). The two package checks can run together. Each browser walkthrough runs separately so the two timing tests never compete for the same Mac. A failure in the first configuration still lets the second finish. Both must pass.

Hosted Macs are shared and vary in speed, so CI does not fail on response times. The job summary lists the slowest feedback, the warm page time and whether the [speed targets](PLAN.md) were met. Browser steps also get five times the usual time to finish, but each result must still appear. The [release check](RELEASE.md#build-and-verify-the-bundle) on your own Mac enforces every speed target.

- Install into a fresh folder, reject changed files, recover an interrupted migration, restore backups and reopen work.
- Require a clean R package check, zero failures, warnings and skips, and every [registered case](../dev/required-cases.txt) with its required assertions.
- Exercise the worker, saved coding replay, isolated patch checks, 100-file import, public examples and Chrome walkthroughs. Check keyboard access, citations, search, notes, manuscript edits, run history, stopping and recovery.
- Recheck the archive, source inventory, installed engine fingerprints, test transcripts, browser results, navigation targets and both case lists before writing the job summary.

The hosted Mac uses available public R binaries. Its disposable installer records exact versions in `packages.lock` and `platform.lock`. The `ci.json` record is separate from a release receipt. [Release checks](RELEASE.md#build-and-verify-the-bundle) enforce the committed locks. Neither check authorizes publication or replaces human or clean-machine acceptance. Keep raw logs, screenshots, workspaces and private installers off GitHub.

## Repeat locally without downloads

Use a clean checkout with full history, a local harnessr repository containing both commits, native R 4.6.1, the installed dependencies and testthat, Node 20 or newer, Ruby, Python 3, Chrome and the [Mac prerequisites](RELEASE.md#before-you-start). Run from the reviewr root. The new folder must be outside both repositories.

```sh
work=$(mktemp -d)
ruby dev/ci/check-workflow.rb
node dev/ci/check.mjs preflight
Rscript --vanilla dev/ci/dependencies.R --local "$work/dependencies"
bash dev/ci/run.sh ../harnessr "$work/dependencies" "$work/results"
node dev/ci/check.mjs report "$work/results"
```

To compare with a specific base, set `CI_BASE` to its full Git SHA. The paired runner also enforces its recorded baseline. Inspect `stable/run.log` and `candidate/run.log` inside the results folder on failure. Each starts with the path to detailed local logs. The hosted failure step reports stage names, script locations, package check totals and registered case IDs. Test titles, messages and paths to private files stay on the runner. Repair the cause and repeat the full check on a clean commit.

When updating harnessr, review the new source, update the pins and checkout revision, verify the package locks and compare both scripted replays. When adding a case, register its file and assertion count. Never reduce another case to keep the total unchanged.
