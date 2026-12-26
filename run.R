# Run this checkout without installing a development package.
options(reviewr.assets = normalizePath("inst", mustWork = TRUE))
for (f in list.files("R", pattern = "[.]R$", full.names = TRUE)) source(f)
run_reviewr()
