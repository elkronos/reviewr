# Only opaque IDs become path components. Display names never become paths.
assets <- function(...) {
  file.path(getOption("reviewr.assets", system.file(package = "reviewr")), ...)
}

as_json <- function(x) {
  as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA, null = "null", na = "null"))
}

read_json <- function(path) jsonlite::read_json(path, simplifyVector = FALSE)

replace_text <- function(path, text) {
  tmp <- tempfile(".pending-", dirname(path))
  on.exit(unlink(tmp))
  writeLines(enc2utf8(text), tmp, useBytes = TRUE)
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
  if (!dir.exists(path) && !dir.create(path, recursive = TRUE, mode = "0700"))
    stop("Cannot create a private project folder.")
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

new_plan <- function(root, question, files) {
  if (!is.character(question) || length(question) != 1L || is.na(question) ||
      nchar(trimws(question)) < 3L || nchar(question) > 600L)
    stop("Enter a question between 3 and 600 characters.")
  if (!is.data.frame(files) || !nrow(files) || nrow(files) > 6L)
    stop("Choose one to six PDF or plain text files.")
  ext <- tolower(tools::file_ext(files$name))
  if (!all(ext %in% c("pdf", "txt"))) stop("Choose PDF or plain text files.")
  if (!isTRUE(all(file.size(files$datapath) > 0 & file.size(files$datapath) <= 10*1024^2)))
    stop("Each file must contain text and be at most 10 MB.")
  id <- short_id()
  temp <- tempfile(".draft-", root)
  private_dir(temp)
  on.exit(unlink(temp, recursive = TRUE))
  papers <- lapply(seq_len(nrow(files)), function(i) {
    filename <- paste0(i, ".", ext[i])
    to <- file.path(temp, filename)
    if (!file.copy(files$datapath[i], to)) stop("Could not copy an input file.")
    list(index = i, name = basename(files$name[i]), file = filename, hash = file_hash(to))
  })
  if (anyDuplicated(vapply(papers, function(p) p$hash, "")))
    stop("Two files have the same contents. Remove the duplicate and try again.")
  plan <- list(id = id, question = trimws(question), papers = papers, created = stamp(),
               schema = 1L, engine = as.character(utils::packageVersion("harnessr")))
  write_json(file.path(temp, "plan.json"), plan)
  if (!file.rename(temp, job_path(root, id))) stop("Could not save the review plan.")
  replace_text(file.path(root, "last"), id)
  id
}

recent_plans <- function(root) {
  ids <- list.files(root, pattern = "^[0-9a-f]{20}$")
  plans <- lapply(ids, function(id) {
    tryCatch({
      x <- read_json(file.path(root, id, "plan.json"))
      list(id = id, question = x$question, created = x$created)
    }, error = function(e) NULL)
  })
  plans <- Filter(Negate(is.null), plans)
  unname(plans[order(vapply(plans, function(x) x$created, ""), decreasing = TRUE)])
}

original_unchanged <- function(dir, doc) {
  path <- file.path(dir, doc$file)
  file.exists(path) && identical(file_hash(path), doc$hash)
}

# Only forward the process settings needed by local tools. Do not forward provider keys.
local_env <- function() {
  keys <- c("PATH", "HOME", "TMPDIR", "LANG", "LC_ALL", "TZ", "USER", "LOGNAME",
            "R_HOME", "R_ARCH", "DYLD_FALLBACK_LIBRARY_PATH", "LD_LIBRARY_PATH")
  env <- Sys.getenv(keys, unset = NA_character_)
  c(env[!is.na(env)], R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep),
    R_ENVIRON_USER = "/dev/null", R_PROFILE_USER = "/dev/null")
}

job_status <- function(dir) {
  path <- file.path(dir, "status.json")
  if (!file.exists(path)) return(list(state = "planned", step = 1L))
  x <- read_json(path)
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

start_worker <- function(dir) {
  if (!job_status(dir)$state %in% c("planned", "paused", "stopped", "failed", "interrupted"))
    stop("This review is already running or finished.")
  attempt <- short_id()
  watch <- private_dir(file.path(dir, attempt))
  # This runs synchronously up to creation of the start receipt. The worker waits
  # for that receipt to avoid racing a short run or an immediate stop.
  child <- processx::process$new(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", assets("worker", "run.R"), dir, attempt),
    env = local_env(), stdout = file.path(watch, "worker.log"), stderr = "2>&1",
    cleanup = FALSE, supervise = FALSE)
  handle <- ps::ps_handle(child$get_pid())
  write_json(file.path(dir, "status.json"),
             list(state = "running", step = 2L, attempt = attempt, pid = child$get_pid(),
                  born = as.numeric(ps::ps_create_time(handle))))
  child
}

stop_worker <- function(dir) {
  x <- job_status(dir)
  if (x$state == "running" && valid_id(x$attempt)) {
    harnessr::hr_request_stop(file.path(dir, x$attempt))
    replace_text(file.path(dir, x$attempt, "requested"), "stop")
  }
  invisible(NULL)
}
