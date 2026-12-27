# Install and recover reviewr on a Mac

This unsigned development bundle is for a Mac that already has the R packages below. It includes reviewr, the installer and the guides. It copies the required dependencies on your Mac. It makes no downloads and needs no account or provider key. Keep the old installation until you have checked your projects.

## Before you start

- Use an Apple silicon Mac with native R 4.6.1, Git, the SQLite command line shell with JSON and `-safe` support, and Poppler 26.08.0 as reported by `pdftools`. The reference machine runs macOS 27.3. Isolated patch checks also require a working `/usr/bin/sandbox-exec`.
- The installer uses the versions in `packages.lock` next to it. In the repository this file is in `packaging`. The two harnessr configurations under test are 0.9.0 (`f35d9e67`) and the development snapshot 0.9.0.9000 (`0e674df8`). Use the stable package for a new review. The installer checks version strings. A different development snapshot can carry the same version.
- Finish or stop any active run. Wait for its final state, save open drafts and stop each reviewr server with Control-C in its Terminal window. Copy the **whole** `~/Documents/reviewr-projects` folder to private storage. It includes sources, notes, writing, linked projects, imports and backups. Keep the copy outside the projects folder.
- Start with a ZIP from a trusted source. Compare its SHA-256 digest with the recorded value. In the folder containing both files, run `shasum -a 256 -c reviewr-0.0.1.9025-macOS-arm64.zip.sha256`. Checksums detect changes. They do not identify the publisher. If macOS blocks a file, leave the system protections in place and report the problem.

## Install and open

1. Unzip the archive. Run **Check reviewr.command** in the extracted folder. It reports missing or mismatched packages. If any are missing, ask whoever maintains your R installation for the specified versions and run the check again.
2. Run **Install reviewr.command**. Look under `~/Applications/reviewr` for the folder named with the app version, short revision and harnessr version. Each build has its own R library. The installer refuses to replace an existing build.
3. **In the installed folder**, double-click **Open reviewr.command**. Keep Terminal running. The app opens in your browser on this Mac. The launcher reuses the same installed build and default workspace when possible. A second server cannot reserve the same projects folder.
4. Try **Project tools → Citation trial → Create practice review**. Start the review, check page 2, save a note, stop the server and reopen. Verify that you can read the note before using your own files. See [the user guide](GUIDE.md) for reading, writing, metadata and code review.

If a command cannot find R, check that `Rscript` is available in Terminal. If a dependency check fails after installation, run **Check reviewr.command** in the installed folder. Reinstall into a new location from a trusted copy if needed. The installer accepts a new parent directory as its first argument when run from Terminal. It never updates the shared R library.

## Update or go back

Install each new version alongside the previous one after making the full copy above. Close older servers even if their browser tabs are gone. Older builds may lack the folder lock. A project can open for inspection when its harnessr version differs, but starting or resuming that plan requires the matching version.

An earlier-format project can be upgraded when you open it. If interrupted, reopen with the **same** new build. It rechecks the original upgrade backup and project before continuing. If that fails, preserve both folders and the pending upgrade record. Do not edit the database, manifest or pending file.

- **Recover a project in this version.** Use **Restore as copy** in **Project tools**. Check the restored citations, draft, decisions, manuscript history and workflow before editing.
- **Return to the previous version.** Stop all servers and workers. Keep the current projects folder under a separate name. Copy the complete pre-update folder back to its original location. Start the earlier build and check recent work. Edits made after the backup remain in the newer folder.
- **Recover one original-format project.** From Terminal in the installed folder, use the command below with a trusted backup folder containing `manifest.json` and a new destination. It verifies the snapshot, keeps the project ID and copies the saved bytes without upgrading them. An existing project with that ID blocks the restore.

```sh
Rscript --vanilla runtime.R restore "/path/to/backup" "/path/to/new-projects" --original
```

From a checkout, substitute `dev/restore.R` for `runtime.R restore`. Omit `--original` for a standalone restore that upgrades the project. Opening an original-format copy in the new app may upgrade it again. A snapshot of one project cannot rebuild a whole linked workflow family. Use the full folder copy for that.

To remove an unused version, first stop it and check your backup. Remove only its versioned folder under `~/Applications/reviewr`. Your projects live separately.

## Get help without sharing research data

Use the maintainer contact in `DESCRIPTION` or [open a public issue](https://github.com/elkronos/reviewr/issues) using a fictional example. Include the build, the steps, what you expected and what you saw. **Check reviewr.command** reports versions and availability. It sends nothing. Review its output before sharing. Leave out paths, screenshots, logs, source material, notes, project folders and credentials.

## Build and verify the bundle

From a clean, committed checkout, run `bash dev/check.sh --release`. It prints a private records directory. The `bundle` subfolder contains the ZIP, its checksum and the extracted files. The checks use a disposable home, install the extracted package, test recovery in separate processes and run the regular package and browser suite. Repeat in a clean checkout for each dependency set. For packaging alone, use `bash dev/build-offline.sh "$HOME/Desktop/reviewr-build"` with a new output directory outside the checkout. A new build needs its own checks.

The offline drills use temporary homes on one configured machine and fictional projects with real project files. Public distribution still needs clean-machine verification, user and accessibility sessions, independent harnessr release checks and a decision on the exact artifact. No live provider is enabled.
