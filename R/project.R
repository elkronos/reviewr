# Only opaque IDs become path components. Display names never become paths.
assets <- function(...) {
  file.path(getOption("reviewr.assets", system.file(package = "reviewr")), ...)
}

as_json <- function(x) {
  as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA, null = "null", na = "null"))
}

read_json <- function(path) jsonlite::read_json(path, simplifyVector = FALSE)

# A full disk can show up only as a warning when a file closes. Compare the
# size on disk so that a short file never replaces a good one.
write_bytes <- function(path, bytes) {
  done <- tryCatch({
    writeBin(bytes,path)
    TRUE
  },error=function(e) FALSE,warning=function(w) FALSE)
  if (!done || !isTRUE(file.size(path)==length(bytes)))
    stop("The save did not finish. Check the free disk space, then try again.")
}

text_bytes <- function(text) {
  if (length(text)) charToRaw(paste0(paste(enc2utf8(text),collapse="\n"),"\n")) else raw()
}

replace_text <- function(path, text) {
  tmp <- tempfile(".pending-", dirname(path))
  on.exit(unlink(tmp,expand=FALSE))
  write_bytes(tmp, text_bytes(text))
  if (!file.rename(tmp, path)) stop("Could not finish the local save.")
}

write_json <- function(path, x) replace_text(path, as_json(x))

short_id <- function() {
  substr(digest::digest(list(Sys.time(), Sys.getpid(), tempfile()), algo = "sha256"), 1, 20)
}

file_hash <- function(path) digest::digest(file = path, algo = "sha256")
stamp <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC")
valid_id <- function(id) is.character(id) && length(id) == 1L && !is.na(id) &&
  grepl("^[0-9a-f]{20}$", id)

private_dir <- function(path) {
  if (!dir.exists(path)) {
    # A second session may create a shared parent between the check and mkdir.
    dir.create(path,recursive=TRUE,mode="0700",showWarnings=FALSE)
    if (!dir.exists(path)) stop("Cannot create a private project folder.")
  }
  normalizePath(path, mustWork = TRUE)
}

job_path <- function(root, id) {
  if (!valid_id(id)) stop("Invalid review ID.")
  file.path(root, id)
}

example_files <- function() {
  paths <- list.files(assets("examples"), pattern = "[.](pdf|txt)$", full.names = TRUE)
  data.frame(name = basename(paths), datapath = paths)
}

new_plan <- function(root, question, files, id=short_id()) {
  if (!is.character(question) || length(question) != 1L || is.na(question) ||
      nchar(trimws(question)) < 3L || nchar(question) > 600L)
    stop("Enter a question between 3 and 600 characters.")
  if (!is.data.frame(files) || !nrow(files))
    stop("Choose between 1 and ",source_limits()$files," PDF or plain text files.")
  check_sources_size(files$name,file.size(files$datapath))
  ext <- tolower(tools::file_ext(files$name))
  if (file.exists(job_path(root,id))) stop("This review is already saved. Open Recent reviews.")
  temp <- tempfile(".draft-", root)
  private_dir(temp)
  on.exit(unlink(temp, recursive = TRUE,expand=FALSE))
  papers <- lapply(seq_len(nrow(files)), function(i) {
    filename <- paste0(i, ".", ext[i])
    to <- file.path(temp, filename)
    if (!file.copy(files$datapath[i], to)) stop("Could not copy an input file.")
    hash <- file_hash(to)
    if (!is.null(files[["hash"]]) && !identical(files[["hash"]][i],hash))
      stop("A saved import changed. Remove the affected file and add it again.")
    entry <- list(index = i, name = basename(files$name[i]), file = filename, hash = hash)
    if (!is.null(files[["coding"]][[i]]))
      entry$coding <- do.call(coded_pair,files[["coding"]][[i]])
    entry
  })
  if (anyDuplicated(vapply(papers, function(p) p$hash, "")))
    stop("Two files have the same contents. Remove the duplicate and try again.")
  ids <- unlist(lapply(papers,function(p) c(p$coding$claim$id,p$coding$finding$id)),use.names=FALSE)
  if (anyDuplicated(ids)) stop("Duplicate coded record ID.")
  plan <- list(id = id, question = trimws(question), papers = papers, created = stamp(),
               schema = 2L, engine = as.character(utils::packageVersion("harnessr")))
  write_json(file.path(temp, "plan.json"), plan)
  if (!file.rename(temp, job_path(root, id))) stop("Could not save the review plan.")
  replace_text(file.path(root, "last"), id)
  id
}

# Opening a project directly and listing it must agree on its identity.
valid_plan_summary <- function(x,id) {
  text <- function(value) is.character(value) && length(value)==1L &&
    !is.na(value) && nzchar(trimws(value))
  is.list(x) && valid_id(id) && identical(id,x[["id"]]) &&
    text(x[["question"]]) && text(x[["created"]])
}

recent_plans <- function(root) {
  ids <- list.files(root, pattern = "^[0-9a-f]{20}$")
  plans <- lapply(ids, function(id) {
    tryCatch({
      x <- read_json(file.path(root, id, "plan.json"))
      # A partial summary must not make sorting every other project fail.
      if (!valid_plan_summary(x,id)) return(NULL)
      status <- file.path(root,id,"status.json")
      complete <- file.exists(status) && tryCatch({
        record <- read_json(status)
        identical(record[["state"]],"complete") && valid_id(record[["attempt"]])
      }, error=function(e) FALSE)
      list(id=id,question=x$question,created=x$created,complete=complete,
           linked=!is.null(x[["lineage"]]),restored=!is.null(x$restored_from))
    }, error = function(e) NULL)
  })
  plans <- Filter(Negate(is.null), plans)
  unname(plans[order(vapply(plans, function(x) x$created, ""), decreasing = TRUE)])
}

original_unchanged <- function(dir, doc) {
  path <- file.path(dir, doc$file)
  # Keep the rest of the review usable if one original disappears,
  # becomes unreadable or is replaced while the project is open.
  tryCatch(isTRUE(utils::file_test("-f",path)) && identical(Sys.readlink(path),"") &&
           file.access(path,4L)==0L && identical(file_hash(path),doc$hash),
           error=function(e) FALSE)
}

# Only forward the process settings needed by local tools. Do not forward provider keys.
local_env <- function() {
  keys <- c("PATH", "HOME", "TMPDIR", "LANG", "LC_ALL", "TZ", "USER", "LOGNAME",
            "R_HOME", "R_ARCH", "DYLD_FALLBACK_LIBRARY_PATH", "LD_LIBRARY_PATH")
  env <- Sys.getenv(keys, unset = NA_character_)
  paths <- .libPaths()
  if (.Platform$OS.type=="unix") paths <- gsub("([][*?\\\\])","\\\\\\1",paths)
  c(env[!is.na(env)], R_LIBS = paste(paths, collapse = .Platform$path.sep),
    R_ENVIRON_USER = "/dev/null", R_PROFILE_USER = "/dev/null")
}

# The attempt is written to status.json before its worker starts. If the app
# closed in between, the folder holds at most the launch record. A worker log
# or a finished step means that work was done and its record has been lost.
never_started <- function(dir, receipts=FALSE) {
  if (!receipts && length(list.files(dir,pattern="^(stage|receipt|pages|excerpt)-[0-9]+[.](json|txt)$"))) return(FALSE)
  all(vapply(list.files(dir,pattern="^[0-9a-f]{20}$",full.names=TRUE),function(path) {
    files <- list.files(path)
    if (!length(files)) return(TRUE)
    identical(files,"attempt.json") && identical(tryCatch(
      read_json(file.path(path,files))[["state"]],error=function(e) "dispatching"),"dispatching")
  },logical(1)))
}

job_status <- function(dir) {
  path <- file.path(dir, "status.json")
  if (!file.exists(path)) {
    if (!never_started(dir))
      stop("The current attempt record is missing. Restore a verified backup.")
    return(list(state = "planned", step = 1L))
  }
  x <- read_json(path)
  if (identical(x,list(state="planned",step=1L)) && !is.null(check_plan(dir)[["lineage"]]) &&
      never_started(dir,receipts=TRUE)) return(x)
  if (!valid_id(x$attempt)) stop("Invalid attempt record.")
  if (x$state == "running") {
    live <- tryCatch({
      handle <- ps::ps_handle(x$pid)
      # JSON timestamps and platform process timestamps can round differently.
      ps::ps_is_running(handle) && abs(as.numeric(ps::ps_create_time(handle)) - x$born) < .001
    }, error = function(e) FALSE)
    if (!isTRUE(live)) {
      latest <- read_json(path)
      if (!identical(latest, x)) return(latest)
      x$state <- "interrupted"
      x$message <- "The worker closed. Resume from the last completed step."
    }
  }
  x
}

stop_worker <- function(dir, expected = NULL) {
  x <- job_status(dir)
  if (!is.null(expected) && !identical(expected, x$attempt))
    stop("This stop request belongs to an earlier attempt.")
  if (x$state == "running" && valid_id(x$attempt)) {
    harnessr::hr_request_stop(file.path(dir, x$attempt))
    replace_text(file.path(dir, x$attempt, "requested"), "stop")
  }
  invisible(NULL)
}
