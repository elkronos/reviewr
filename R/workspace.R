# Closed workspaces can include linked reviews, unfinished imports and code
# tasks. Preserve their bytes together, without running migrations or querying
# the live databases. Only local commands can choose filesystem paths.
workspace_dir <- function(path) {
  if (!dir.exists(path) || !identical(Sys.readlink(path),""))
    stop("Choose an existing folder, without a symbolic link.")
  normalizePath(path,mustWork=TRUE)
}

workspace_new <- function(path,source) {
  name <- basename(path)
  if (!nzchar(name) || name %in% c(".","..") || grepl("[[:cntrl:]]",name))
    stop("Choose a new folder name.")
  parent <- normalizePath(dirname(path),mustWork=TRUE)
  if (!dir.exists(parent) || startsWith(paste0(parent,"/"),paste0(source,"/")))
    stop("Choose a destination outside the source folder.")
  path <- file.path(parent,name)
  if (file.exists(path) || isTRUE(nzchar(Sys.readlink(path),keepNA=TRUE)))
    stop("The destination already exists. Choose a new folder.")
  path
}

# Check special files without opening them (in particular named pipes).
workspace_regular <- function(root) {
  check <- processx::run("/usr/bin/find",c("-P",".","!","-type","d","!","-type","f","-print"),
    wd=root,env=local_env(),error_on_status=FALSE)
  if (check$status!=0L || nzchar(check$stdout) || nzchar(check$stderr))
    stop("The folder contains a link, special file or unreadable folder. Keep the original and check its contents.")
}

workspace_inventory <- function(root) {
  workspace_regular(root)
  files <- dirs <- character()
  queue <- root
  while (length(queue)) {
    if (any(file.access(queue,5L)!=0L)) stop("Cannot read every folder.")
    paths <- list.files(queue,all.files=TRUE,no..=TRUE,full.names=TRUE)
    if (anyNA(paths) || any(Sys.readlink(paths)!="") || any(file.access(paths,4L)!=0L))
      stop("Cannot read every workspace file.")
    queue <- paths[dir.exists(paths)]
    dirs <- c(dirs,queue)
    files <- c(files,paths[!dir.exists(paths)])
  }
  relative <- function(x) sort(substring(x,nchar(root)+2L),method="radix")
  # Finder metadata and temporary server and launch locks have no project
  # data. Keep actual database journals, hidden files and empty folders.
  rel <- relative(files[basename(files)!=".DS_Store"])
  rel <- setdiff(rel,c(".server.sqlite3",paste0(".server.sqlite3",c("-journal","-wal","-shm"))))
  rel <- rel[!grepl("^[.]launch[.]sqlite3(-journal|-shm|-wal)?$",basename(rel))]
  bytes <- file.size(file.path(root,rel))
  if (!length(rel) || anyNA(bytes)) stop("There are no readable workspace files to copy.")
  hashes <- vapply(file.path(root,rel),file_hash,"",USE.NAMES=FALSE)
  list(dirs=relative(dirs),files=rel,hashes=hashes,bytes=sprintf("%.0f",sum(bytes)))
}

workspace_summary <- function(index) {
  fingerprint <- digest::digest(as_json(lapply(index,as.list)),algo="sha256",serialize=FALSE)
  list(files=length(index$files),folders=length(index$dirs),bytes=index$bytes,
       projects=sum(grepl("^[0-9a-f]{20}/plan[.]json$",index$files)),
       code=sum(grepl("^Code reviews/[0-9a-f]{20}/review[.]json$",index$files)),
       fingerprint=fingerprint)
}

# Name the item, so one damaged review can be repaired or moved aside.
workspace_state <- function(kind,id,read) {
  tryCatch(read(),error=function(e) stop("The ",kind," in folder ",id,
    " could not be read. Restore it, or move that folder somewhere safe outside the projects folder, then try again. ",
    conditionMessage(e),call.=FALSE))
}

workspace_idle <- function(root) {
  for (id in list.files(root,pattern="^[0-9a-f]{20}$")) {
    path <- job_path(root,id)
    state <- workspace_state("review",id,function() job_status(path)[["state"]])
    if (!isTRUE(state %in% c("planned","paused","stopped","complete","interrupted","failed")))
      stop("A review may still be running. Reopen it, wait for it to settle and stop the server.")
  }
  for (id in list.files(patch_dir(root),pattern="^[0-9a-f]{20}$")) {
    item <- workspace_state("code task",paste0("Code reviews/",id),
      function() read_json(file.path(patch_dir(root),id,"review.json")))
    if (!isTRUE(item[["status"]] %in% c("ready","passed","incomplete","blocked","approved","declined","repair")))
      stop("A code check may still be running. Reopen the task and wait for a final result.")
  }
}

workspace_manifest <- function(folder) {
  expected <- c("projects","workspace.json","workspace.sha256")
  if (!setequal(setdiff(list.files(folder,all.files=TRUE,no..=TRUE),".DS_Store"),expected))
    stop("Select a complete workspace backup, including its records.")
  file <- file.path(folder,"workspace.json")
  sums <- file.path(folder,"workspace.sha256")
  if (!identical(readLines(sums,warn=FALSE),file_hash(file)))
    stop("The backup record changed. Keep the original and choose another backup.")
  meta <- read_json(file)
  if (!identical(names(meta),c("format","id","created","contents")) ||
      !identical(meta[["format"]],1L) || !valid_id(meta[["id"]]) ||
      !is.character(meta[["created"]]) || !isTRUE(grepl("^[0-9T:.Z-]+$",meta[["created"]])))
    stop("Unsupported workspace backup.")
  meta
}

workspace_verify <- function(folder) {
  folder <- workspace_dir(folder)
  workspace_regular(folder)
  meta <- workspace_manifest(folder)
  root <- workspace_dir(file.path(folder,"projects"))
  index <- workspace_inventory(root)
  if (!identical(meta$contents,workspace_summary(index)) || !identical(workspace_manifest(folder),meta))
    stop("Workspace backup files changed. Keep the original and choose another backup.")
  list(meta=meta,index=index)
}

workspace_copy <- function(source,dest,index) {
  if (!dir.create(dest,mode="0700")) stop("Cannot create the new projects folder.")
  for (dir in index$dirs)
    if (!dir.create(file.path(dest,dir),mode="0700")) stop("Cannot create a project subfolder.")
  # The copy list comes only from scanning the source directory. It never
  # comes from a manifest, which is used for comparisons only.
  if (!all(file.copy(file.path(source,index$files),file.path(dest,index$files),copy.date=TRUE)))
    stop("Cannot copy all files. Check permissions and available space.")
  if (!identical(workspace_inventory(dest),index) || !identical(workspace_inventory(source),index))
    stop("Files changed while copying. Keep the original and try again.")
}

# Build beside the destination. Interrupted work stays out of the history
# and a retry never overwrites a project or a previous backup.
workspace_stage <- function(source,dest,write) {
  dest <- workspace_new(dest,source)
  stage <- tempfile(".pending-",dirname(dest))
  if (!dir.create(stage,mode="0700")) stop("Cannot prepare a private folder.")
  on.exit(unlink(stage,recursive=TRUE,expand=FALSE))
  result <- write(stage)
  if (!file.rename(stage,workspace_new(dest,source))) stop("Could not finish the copy.")
  result
}

workspace_sections <- function(names) {
  grepl("^([0-9a-f]{20}|Imports|Code reviews|Backups|Reader archives|Workflow templates|Exports|Manuscripts)$",names)
}

workspace_backup <- function(root,dest) {
  root <- workspace_dir(root)
  workspace_regular(root)
  if (!any(workspace_sections(list.files(root)))) stop("Choose a reviewr projects folder with saved work.")
  workspace_recovery(root)
  project_lock(root,workspace_stage(root,dest,function(stage) {
    workspace_idle(root)
    index <- workspace_inventory(root)
    if (!any(workspace_sections(sub("/.*$","",index$files)) & grepl("/",index$files,fixed=TRUE)))
      stop("Choose a reviewr projects folder with saved work.")
    workspace_copy(root,file.path(stage,"projects"),index)
    workspace_idle(root)
    meta <- list(format=1L,id=short_id(),created=stamp(),contents=workspace_summary(index))
    path <- file.path(stage,"workspace.json")
    write_json(path,meta)
    writeLines(file_hash(path),file.path(stage,"workspace.sha256"))
    if (!identical(workspace_manifest(stage),meta)) stop("Could not verify the backup record.")
    meta
  }),server=TRUE)
}

workspace_restore <- function(backup,dest) {
  backup <- workspace_dir(backup)
  workspace_stage(backup,dest,function(stage) {
    checked <- workspace_verify(backup)
    workspace_copy(file.path(backup,"projects"),file.path(stage,"projects"),checked$index)
    if (!identical(workspace_manifest(backup),checked$meta)) stop("The backup changed during recovery.")
    marker <- list(format=1L,id=short_id(),created=stamp(),backup=checked$meta$id)
    write_json(file.path(stage,"recovered.json"),marker)
    if (!identical(workspace_recovery(file.path(stage,"projects")),marker))
      stop("Could not mark the recovered copy.")
    checked$meta
  })
}

workspace_recovery <- function(root) {
  if (basename(root)!="projects") return(NULL)
  parent <- dirname(root)
  if (file.exists(file.path(parent,"workspace.json")) || file.exists(file.path(parent,"workspace.sha256")))
    stop("Restore a separate copy before opening a workspace backup.")
  path <- file.path(parent,"recovered.json")
  if (!file.exists(path)) return(NULL)
  meta <- read_json(path)
  if (!identical(meta[["format"]],1L) || !valid_id(meta[["id"]]) || !valid_id(meta[["backup"]]))
    stop("The recovered workspace record is damaged. Keep the files and restore a separate copy.")
  meta
}
