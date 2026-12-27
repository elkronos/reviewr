# A single, recoverable tray for the next review. Each acknowledged change
# has a new revision so another browser cannot append to an outdated list.
source_limits <- function() read_json(assets("worker","limits.json"))

check_sources_size <- function(names, sizes, limits=source_limits()) {
  if (!length(names) || length(names)>limits$files)
    stop("Choose between 1 and ",limits$files," PDF or plain text files.")
  if (!all(tolower(tools::file_ext(names)) %in% c("pdf","txt")))
    stop("Choose PDF or plain text files.")
  if (!isTRUE(all(is.finite(sizes) & sizes>0 & sizes<=limits$fileMB*1024^2)))
    stop("Each file must contain text and be at most ",limits$fileMB," MB.")
  if (sum(sizes)>limits$totalMB*1024^2)
    stop("The review can hold up to ",limits$totalMB," MB in total.")
}

intake_dir <- function(root) private_dir(file.path(root,"Imports"))
intake_path <- function(home, item) {
  if (!isTRUE(item$ext %in% c("pdf","txt"))) stop("Invalid import file.")
  paste0(job_path(home,item$id),".",item$ext)
}

empty_intake <- function() list(id=NULL,revision="empty",question="",items=list())

intake_state <- function(root,locked=FALSE) {
  home <- intake_dir(root)
  file <- file.path(home,"pending.json")
  empty <- empty_intake()
  if (!file.exists(file)) return(empty)
  state <- tryCatch(read_json(file),error=function(e) NULL)
  text <- function(x) is.character(x) && length(x)==1L && !is.na(x)
  valid <- function(r) is.list(r) && valid_id(r[["id"]]) &&
    text(r[["name"]]) && identical(basename(r$name),r$name) &&
    isTRUE(r[["ext"]] %in% c("pdf","txt")) &&
    identical(tolower(tools::file_ext(r$name)),r$ext) &&
    text(r[["hash"]]) && grepl("^[a-f0-9]{64}$",r$hash) &&
    is.numeric(r[["size"]]) && length(r$size)==1L && is.finite(r$size) && r$size>0
  # Check the manifest before any operation that can unlink a staged file.
  # A missing paper can still be removed from an otherwise healthy list.
  if (!is.list(state) || !valid_id(state[["id"]]) || !valid_id(state[["revision"]]) ||
      !text(state[["question"]]) || nchar(state$question)>600L ||
      !is.list(state[["items"]]) || !length(state$items) ||
      !all(vapply(state$items,valid,logical(1))) ||
      anyDuplicated(vapply(state$items,function(r) r$id,"")) ||
      anyDuplicated(vapply(state$items,function(r) r$hash,"")))
    stop("The saved import is incomplete. Keep the Imports folder and restore a valid paper list.")
  published <- job_path(root,state$id)
  if (!file.exists(file.path(published,"plan.json"))) return(state)
  # A crash between publication and cleanup can leave the only good copy in
  # Imports. Compare both versions under the same lock used to add papers.
  if (!locked) return(project_lock(home,intake_state(root,locked=TRUE)))
  paths <- vapply(state$items,function(r) intake_path(home,r),"")
  complete <- tryCatch({
    plan <- check_plan(published)
    papers <- plan$papers
    identical(plan$question,trimws(state$question)) &&
      length(papers)==length(paths) && all(vapply(seq_along(paths),function(i) {
        row <- state$items[[i]]
        p <- papers[[i]]
        identical(row$hash,p$hash) && identical(row$name,p$name) &&
          original_unchanged(published,p) &&
          (!file.exists(paths[i]) || identical(file_hash(paths[i]),row$hash))
      },logical(1)))
  },error=function(e) FALSE)
  if (complete) {
    if (unlink(paths,expand=FALSE)!=0L || unlink(file,expand=FALSE)!=0L)
      stop("The project was saved but the temporary copies could not be cleared.")
    return(empty)
  }
  state$id <- short_id()
  state$revision <- short_id()
  write_json(file,state)
  state
}

intake_summary <- function(state) {
  list(revision=state$revision,question=state$question,limits=source_limits(),
       items=lapply(state$items,function(x) x[c("id","name","size")]))
}

inspect_upload <- function(path,ext,limits) {
  if (ext=="pdf") {
    info <- tryCatch(suppressMessages(pdftools::pdf_info(path)),error=function(e) NULL)
    if (!length(info$pages) || info$pages<1L || isTRUE(info$locked))
      stop("Choose an unlocked, readable PDF.")
    if (info$pages>limits$pages) stop("This PDF exceeds ",limits$pages," pages.")
  } else {
    raw <- readBin(path,"raw",n=file.size(path))
    if (any(raw==as.raw(0)) || !validUTF8(rawToChar(raw)))
      stop("Choose a UTF-8 text file without embedded NULs.")
    text <- rawToChar(raw)
    Encoding(text) <- "UTF-8"
    if (nchar(text)>limits$characters)
      stop("This text exceeds ",limits$characters," characters.")
  }
}

intake_update <- function(root, revision, op, question="", upload=NULL, item=NULL) {
  home <- intake_dir(root)
  project_lock(home,{
    state <- intake_state(root,locked=TRUE)
    if (!identical(revision,state$revision)) stop("The paper list changed in another window. Reload before continuing.")
    if (!is.character(question) || length(question)!=1L || is.na(question) || nchar(question)>600L)
      stop("Use at most 600 characters for your question.")
    path <- file.path(home,"pending.json")
    if (is.null(state$id)) state$id <- short_id()
    state$question <- question
    rows <- state$items
    remove <- character()
    if (op=="add") {
      if (!is.data.frame(upload) || nrow(upload)!=1L) stop("Choose a single paper for this upload.")
      name <- basename(upload$name[[1L]])
      src <- upload$datapath[[1L]]
      size <- file.size(src)
      limits <- source_limits()
      check_sources_size(c(vapply(rows,function(r) r$name,""),name),
                         c(vapply(rows,function(r) r$size,numeric(1)),size),limits)
      ext <- tolower(tools::file_ext(name))
      hash <- file_hash(src)
      duplicate <- Filter(function(r) identical(r$hash,hash),rows)
      if (length(duplicate)) stop("Already added as ",duplicate[[1L]]$name,".")
      inspect_upload(src,ext,limits)
      entry <- list(id=short_id(),ext=ext,name=name,size=size,hash=hash)
      dest <- intake_path(home,entry)
      if (!file.copy(src,dest) || !identical(file_hash(dest),hash)) {
        unlink(dest,expand=FALSE)
        stop("Could not keep a local copy. Check free disk space and retry.")
      }
      state$items <- c(rows,list(entry))
    } else if (op=="remove") {
      i <- match(item,vapply(rows,function(r) r$id,""))
      if (length(i)!=1L || is.na(i)) stop("Select an imported paper.")
      remove <- intake_path(home,rows[[i]])
      state$items <- rows[-i]
    } else if (op=="clear" || op=="plan") {
      if (!length(rows)) stop("Add at least one paper before continuing.")
      files <- data.frame(name=vapply(rows,function(r) r$name,""),
                          datapath=vapply(rows,function(r) intake_path(home,r),""),
                          hash=vapply(rows,function(r) r$hash,""))
      if (op=="plan") {
        new_plan(root,question,files,id=state$id)
      }
      state$items <- list()
      remove <- files$datapath
    } else if (op!="question" || !length(rows)) stop("No paper list to update.")
    state$revision <- short_id()
    if (!length(state$items)) {
      if (unlink(path,expand=FALSE)!=0L) stop("Unable to clear the paper list.")
    } else {
      tryCatch(write_json(path,state),error=function(e) {
        if (op=="add") unlink(dest,expand=FALSE)
        stop(e)
      })
    }
    if (length(remove)) unlink(remove,expand=FALSE)
    if (op=="plan") state$id else intake_state(root,locked=TRUE)
  })
}
