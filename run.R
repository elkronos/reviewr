# Run this checkout without installing a development package.
options(reviewr.assets = normalizePath("inst", mustWork = TRUE))
for (f in list.files("R", pattern = "[.]R$", full.names = TRUE)) source(f)
args <- commandArgs(trailingOnly = TRUE)
run_reviewr(port = if (length(args)) as.integer(args[[1L]]) else 8776L)
