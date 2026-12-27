# Read a local export using only its public files. Never source the app.
# Optional filters use literal values for kind, item_id, source_version or status.
args <- commandArgs(trailingOnly=TRUE)
if (!length(args)) stop("Pass the export folder followed by optional field=value filters.")
root <- normalizePath(args[[1]],mustWork=TRUE)
meta <- jsonlite::read_json(file.path(root,"manifest.json"),simplifyVector=FALSE)
if (!isTRUE(meta$schema_version %in% 1:2)) stop("Unsupported export format.")
files <- c("evidence","history","unresolved","references","reference_history","attempts")
if (meta$schema_version==2L) files <- c(files,"links","library_history")
for (name in files) {
  f <- paste0(name,".jsonl")
  path <- file.path(root,f)
  if (!identical(digest::digest(file=path,algo="sha256"),meta$hashes[[f]]))
    stop("An export file changed.")
  lines <- readLines(path,encoding="UTF-8")
  if (length(lines)!=meta$counts[[name]]) stop("Unexpected row count.")
  if (name=="evidence") evidence <- lines
}
for (filter in args[-1]) {
  key <- sub("=.*","",filter)
  if (!grepl("=",filter,fixed=TRUE) || !key %in% c("kind","item_id","source_version","status"))
    stop("Use kind, item_id, source_version or status.")
  value <- sub("^[^=]*=","",filter)
  evidence <- Filter(function(x) identical(jsonlite::fromJSON(x)[[key]],value),evidence)
}
writeLines(evidence)
