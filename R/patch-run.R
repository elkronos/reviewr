# A result upload alone remains a read-only summary. The local registrar
# can pair it with its adjacent run metadata, patch and a trusted checkout.
patch_bytes <- function(file) {
  if (!file.exists(file) || dir.exists(file) || !isTRUE(file.size(file)<=512*1024))
    stop("Choose a local patch under 512 KiB.")
  bytes <- readBin(file,"raw",n=512*1024+1L)
  if (length(bytes)>512*1024 || any(bytes==as.raw(0))) stop("Choose a UTF-8 text patch.")
  text <- rawToChar(bytes)
  if (!validUTF8(text)) stop("Use UTF-8 for the proposal.")
  Encoding(text) <- "UTF-8"
  text
}

patch_saved_run <- function(path) {
  home <- dirname(path)
  meta <- file.path(home,"run.json")
  diff <- file.path(home,"patch.diff")
  files <- c(path,meta,diff)
  if (basename(path)!="result.json" || !all(file.exists(files)) ||
      any(dir.exists(files)) || any(nzchar(Sys.readlink(files))) ||
      !all(file.size(files)<=c(5*1024^2,5*1024^2,512*1024)))
    stop("Choose result.json alongside the original run.json and patch.diff.")
  hashes <- vapply(files,file_hash,"",USE.NAMES=FALSE)
  summary <- coding_summary(path)
  run <- read_json(meta)
  result <- read_json(path)
  patch <- patch_bytes(diff)
  base <- result[["base_commit"]]
  id <- result[["run_id"]]
  if (!is.character(id) || length(id)!=1L || !nzchar(id) ||
      anyDuplicated(names(run)) || anyDuplicated(names(result)) ||
      !identical(run[["run_id"]],id) || !identical(run[["base_commit"]],base) ||
      !is.character(base) || !isTRUE(grepl("^[a-f0-9]{40}$",base)) ||
      !identical(result[["applied"]],FALSE) || !is.null(result[["delivered"]]) ||
      length(result[["secrets_found"]]) || !summary$status %in% c("passed","failed","submitted") ||
      !nzchar(patch) || !isTRUE(result[["patch_lines"]]==length(strsplit(patch,"\n",fixed=TRUE)[[1L]])) ||
      !identical(hashes,vapply(files,file_hash,"",USE.NAMES=FALSE)))
    stop("Use matching records for a completed, unapplied patch with a pinned base.")
  list(patch=patch,run=list(result=hashes[1L],metadata=hashes[2L],patch=hashes[3L],
                            base=base,summary=summary))
}

patch_run_matches <- function(root,path) {
  result <- file_hash(path)
  rows <- patch_list(root)
  Filter(function(item) tryCatch({
    pin <- patch_read(job_path(patch_dir(root),item$id))$pin
    is.null(pin$parent) && identical(pin$run$result,result)
  },error=function(e) FALSE),rows)
}
