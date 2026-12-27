# Run from a reviewr checkout. The installed Mac copy uses runtime.R.
options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
workspace_command(commandArgs(TRUE))
