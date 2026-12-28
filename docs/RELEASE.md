# Install and recover reviewr on a Mac

**If you have the private Offline installer folder**, double-click **Check reviewr.command** there, then follow the installation steps below. It contains copies of the 42 R packages from the tested Mac. Keep this copy private on that Mac. It can restore the application even if your user library changes.

**If you have the small ZIP**, you need an existing installation of those packages. The ZIP includes the app, installer and guides. Both options are unsigned development builds. They need the same system tools and neither makes downloads or requires an account.

## Before you start

- Use an Apple silicon Mac with native R 4.6.1, Git, the SQLite command line shell with JSON and `-safe` support, and Poppler 26.08.0 as reported by `pdftools`. The reference machine runs macOS 27.3. Isolated patch checks also require a working `/usr/bin/sandbox-exec`.
- The installer uses the versions in `packages.lock` next to it. In the repository this file is in `packaging`. The two harnessr configurations under test are 0.9.0 (`f35d9e67`) and the development snapshot 0.9.0.9000 (`bf028df4`). Use the stable package for a new review. The small ZIP selects packages by version. A different development snapshot can carry the same version. The private installer and the installed app also compare package files against the saved checksums.
- Finish or stop any active run. Wait for its final state, save open drafts and stop each reviewr server with Control-C in its Terminal window. Copy the **whole** `~/Documents/reviewr-projects` folder to private storage. It includes sources, notes, writing, linked projects, imports and backups. Keep the copy outside the projects folder.
- Start with a ZIP from a trusted source. Compare its SHA-256 digest with the recorded value. In the folder containing both files, run `shasum -a 256 -c reviewr-0.0.1.9034-macOS-arm64.zip.sha256`. Checksums detect changes. They do not identify the publisher. If macOS blocks a file, leave the system protections in place and report the problem.

## Install and open

1. Unzip the archive if necessary. Run **Check reviewr.command** in the extracted folder. It reports missing or mismatched packages. If any are missing, ask whoever maintains your R installation for the specified versions and run the check again.
2. Run **Install reviewr.command**. Look under `~/Applications/reviewr` for the folder named with the app version, short revision and harnessr version. Each build has its own R library. The installer refuses to replace an existing build.
3. **In the installed folder**, double-click **Open reviewr.command**. Keep Terminal running. The app opens in your browser on this Mac. The launcher reuses the same installed build and default workspace when possible. A second server cannot reserve the same projects folder.
4. Try **Project tools → Citation trial → Create practice review**. Start the review, check page 2, save a note, stop the server and reopen. Verify that you can read the note before using your own files. See [the user guide](GUIDE.md) for reading, writing, metadata and code review.

If a command cannot find R, check that `Rscript` is available in Terminal. If a dependency check fails after installation, run **Check reviewr.command** in the installed folder. Reinstall into a new location from a trusted copy if needed. The installer accepts a new parent directory as its first argument when run from Terminal. It never updates the shared R library.

## Keep a private offline installer

On the prepared Mac, open Terminal in the extracted ZIP folder. Choose a new destination outside the repository and your R libraries.

```sh
Rscript --vanilla runtime.R prepare "$HOME/Downloads/Offline installer"
```

The command checks the dependencies, copies only the required packages, compares their files, and tests the copy before making it available. It refuses an existing destination. Keep the whole folder together. The copied packages can contain local installation metadata and compiled code. Do not add them to Git, upload the folder or treat it as a portable R installation. R, Git, SQLite and required system libraries still need to work on this Mac.

If a file check fails, keep the project folder and restore a trusted copy of the installer. Never edit the file lists to make the check pass.

## Back up all reviews

1. Save your work, wait for jobs and code checks to finish or stop, then press Control-C in each server's Terminal window. Closing the browser alone leaves the server running.
2. In the installed folder or checkout, double-click **Manage backups.command**. Enter the number for **Back up my usual workspace**. This copies `~/Documents/reviewr-projects`. Wait for **Backup saved and checked** and keep the folder it names. Press Return without a number to cancel a menu choice.
3. To check an existing copy, choose **Check a backup**. To recover, choose **Restore a backup as a separate copy** and select the backup by date. Each restore creates a new folder. Open the menu again and choose **Open a recovered copy**. The browser says **Recovered copy**. Check a saved note, manuscript and linked workflow before continuing.
4. **Open reviewr.command** still opens your usual workspace. Edits in the recovered copy stay there. To preserve them, stop its server and choose **Back up a recovered copy**.

In Finder, choose **Go → Go to Folder** and enter `~/Library/Application Support/reviewr`. The **Backups** and **Recovered** folders use local dates. Keep each dated folder intact. Copy a backup to separate private storage for protection against drive failure. It contains unencrypted research data, including private notes, saved code and earlier exports. Repositories outside the projects folder and browser preferences stay separate.

The check compares file contents, file names and folders. It skips Finder metadata and temporary server and launch locks. It refuses symbolic links, special files, changes during copying and existing destinations. It preserves saved files as they are, including any earlier damage. Only open copies from a trusted source.

For a different location, use Terminal in the installed folder. Choose new destinations under existing parent folders. Replace the sample paths. From a checkout, use `dev/workspace.R` in place of `runtime.R workspace`.

```sh
Rscript --vanilla runtime.R workspace backup "$HOME/Documents/reviewr-projects" "/path/to/backup"
Rscript --vanilla runtime.R workspace check "/path/to/backup"
Rscript --vanilla runtime.R workspace restore "/path/to/backup" "/path/to/recovered"
Rscript --vanilla runtime.R workspace open "/path/to/recovered"
```

## Update or go back

Install each new version alongside the previous one after making the full copy above. Close older servers even if their browser tabs are gone. Older builds may lack the folder lock. A project can open for inspection when its harnessr version differs, but starting or resuming that plan requires the matching version.

An earlier-format project can be upgraded when you open it. If interrupted, reopen with the **same** new build. It rechecks the original upgrade backup and project before continuing. If that fails, preserve both folders and the pending upgrade record. Do not edit the database, manifest or pending file.

- **Recover a project in this version.** Use **Restore as copy** in **Project tools**. Check the restored citations, draft, decisions, manuscript history and workflow before editing.
- **Return to the previous version.** Stop all servers and workers. Keep the current projects folder under a separate name. Restore the pre-update backup to a fresh location. Before opening it, copy the recovered `projects` folder to the vacant `~/Documents/reviewr-projects` location. Start the earlier build and check recent work. Edits made after the backup remain in the newer folder.
- **Recover one original-format project.** From Terminal in the installed folder, use the command below with a trusted backup folder containing `manifest.json` and a new destination. It verifies the snapshot, keeps the project ID and copies the saved bytes without upgrading them. An existing project with that ID blocks the restore.

```sh
Rscript --vanilla runtime.R restore "/path/to/backup" "/path/to/new-projects" --original
```

From a checkout, substitute `dev/restore.R` for `runtime.R restore`. Omit `--original` for a standalone restore that upgrades the project. Opening an original-format copy in the new app may upgrade it again. A snapshot of one project cannot rebuild a whole linked workflow family. Use the full folder copy for that.

To remove an unused version, first stop it and check your backup. Remove only its versioned folder under `~/Applications/reviewr`. Your projects live separately.

## Get help without sharing research data

Use the maintainer contact in `DESCRIPTION` or [open a public issue](https://github.com/elkronos/reviewr/issues) using a fictional example. Include the build, the steps, what you expected and what you saw. **Check reviewr.command** reports versions and availability. It sends nothing. Review its output before sharing. Leave out paths, screenshots, logs, source material, notes, project folders and credentials.

## Build and verify the bundle

Run from a clean checkout that includes the history back to `2010fcd`. Use Node 20 or later, Chrome, testthat and the system tools listed above. The release checks require the isolated patch runner. Set `CHROME` if you keep Chrome outside Applications.

Keep harnessr 0.9.0 and 0.9.0.9000 in separate R libraries. Each argument below is the library directory that contains the corresponding `harnessr` folder. Replace the two sample paths. Use a new output folder outside Git.

```sh
out="$HOME/Desktop/reviewr-check-$(git rev-parse --short HEAD)"
node dev/release.mjs "$out" "/path/to/stable-library" "/path/to/development-library"
node dev/release.mjs --verify "$out"
```

Keep the Mac lid open. The paired run uses macOS `caffeinate` to prevent idle system sleep until the runner exits. The display can still sleep. Closing the lid or manually sleeping the Mac can interrupt a check.

The first command builds once. Two fresh local checkouts each unpack the same ZIP, run the installer in a disposable home and check the bundled R source package. The browser walkthroughs take turns so each can measure response times independently. The runner checks individual results against the baseline and the current case list, verifies the harnessr code used by each installation and checks navigation targets and source hashes. All required checks must finish successfully. A missing or failed result leaves the output without a passing report. Read `stable/run.log` and `candidate/run.log` and use a new directory after correcting the problem.

- **release.json** records the exact commit and ZIP, package fingerprints, individual evidence file hashes and navigation results. This file appears only after both configurations pass. A local script can read it without opening project data. It carries no approval to distribute software.
- **Offline installer** includes the stable R packages. Keep it and the detailed logs private. The logs contain local paths. The small ZIP and its checksum are separate.
- **--verify** checks the results again against the same clean checkout and the recorded files. It runs the private installation check. It makes no downloads and does not repeat the full test suite. Only use records and installers from a trusted source.

For one local configuration run `bash dev/check.sh --release`. To build without testing, use `bash dev/build-offline.sh "$HOME/Desktop/reviewr-build"` with a new destination. A single run or an untested rebuild cannot replace the paired check.

The offline drills use temporary homes on one configured machine and fictional projects with real project files. Public distribution still needs clean-machine verification, user and accessibility sessions, independent harnessr release checks and a decision on the exact artifact. No live provider is enabled.
