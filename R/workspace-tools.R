# Whole-workspace copies stay outside the browser and the live projects tree.
# The same commands work from the checkout and the installed Mac package.
workspace_home <- function() {
  base <- if (identical(Sys.info()[["sysname"]],"Darwin"))
    "~/Library/Application Support/reviewr" else "~/.local/share/reviewr"
  path.expand(base)
}

workspace_label <- function() {
  paste0(format(Sys.time(),"%Y-%m-%d_%H-%M-%S"),"_",substr(short_id(),1L,8L))
}

workspace_pattern <- function() {
  "^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}_[a-f0-9]{8}(_from-copy)?$"
}

workspace_date <- function(label) {
  paste(substr(label,1L,10L),chartr("-",":",substr(label,12L,19L)))
}

workspace_list <- function(home) {
  names <- list.files(home,pattern=workspace_pattern())
  paths <- file.path(home,names)
  rev(sort(paths[dir.exists(paths) & Sys.readlink(paths)==""],method="radix"))
}

workspace_choose <- function(labels,ask) {
  if (!length(labels)) {
    cat("No copies here yet.\n")
    return(NULL)
  }
  for (i in seq_along(labels)) cat(sprintf("  %d  %s\n",i,labels[i]))
  cat("\nChoose a number, or press Return to cancel. ")
  value <- trimws(ask())
  if (!length(value) || !nzchar(value)) return(NULL)
  selected <- match(value,as.character(seq_along(labels)))
  if (is.na(selected)) stop("Choose a number from the list.")
  selected
}

workspace_menu <- function(ask) {
  home <- workspace_home()
  root <- path.expand("~/Documents/reviewr-projects")
  cat("\nreviewr  /  All reviews\n\n",
      "Backups include papers, private notes and code reviews.\n",
      "Keep the entire folder private. Copies are stored on this Mac.\n\n",sep="")
  op <- workspace_choose(c("Back up my usual workspace","Check a backup",
                           "Restore a backup as a separate copy","Open a recovered copy",
                           "Back up a recovered copy"),ask)
  if (is.null(op)) return(NULL)
  backups <- file.path(home,"Backups")
  copies <- file.path(home,"Recovered")
  if (op==1L) {
    if (!dir.exists(root)) stop("No default projects folder found. Start a review first.")
    return(c("backup",root,file.path(private_dir(backups),workspace_label())))
  }
  files <- workspace_list(if (op>=4L) copies else backups)
  cat(if (op>=4L) "\nRecovered copies, newest first\n" else "\nBackups, newest first\n")
  labels <- basename(files)
  suffix <- ifelse(endsWith(labels,"_from-copy"),"  (from a recovered copy)","")
  choices <- if (length(files)) paste0(workspace_date(labels),"  ",substr(labels,21L,28L),suffix)
  i <- workspace_choose(choices,ask)
  if (is.null(i)) return(NULL)
  if (op==2L) return(c("check",files[i]))
  if (op==4L) return(c("open",files[i]))
  if (op==5L) return(c("backup",workspace_copy_root(files[i]),
                        file.path(private_dir(backups),paste0(workspace_label(),"_from-copy"))))
  c("restore",files[i],file.path(private_dir(copies),workspace_label()))
}

workspace_copy_root <- function(folder) {
  root <- workspace_dir(file.path(workspace_dir(folder),"projects"))
  if (is.null(workspace_recovery(root))) stop("Choose a recovered workspace folder.")
  root
}

workspace_command <- function(args) {
  if (!length(args)) {
    input <- file("stdin","r")
    on.exit(close(input))
    args <- workspace_menu(function() readLines(input,n=1L,warn=FALSE))
    if (is.null(args)) return(invisible(NULL))
  }
  action <- args[1]
  if (action=="open" && length(args) %in% c(2L,4L)) {
    root <- workspace_copy_root(args[2])
    port <- NULL
    if (length(args)==4L) {
      port <- suppressWarnings(as.integer(args[3]))
      if (is.na(port) || port<1024L || port>65535L || args[4]!="--no-browser")
        stop("Choose a local port and --no-browser.")
    }
    cat("\nOpening the recovered copy. Stop with Control-C when finished.\n")
    return(run_reviewr(root,port=port,launch.browser=is.null(port)))
  }
  if (action=="backup" && length(args)==3L) {
    cat("\nCopying the closed workspace and checking its files...\n")
    result <- workspace_backup(args[2],args[3])
    cat("Backup saved and checked.\n")
  } else if (action=="check" && length(args)==2L) {
    result <- workspace_verify(args[2])$meta
    cat("\nAll files match the backup record.\n")
  } else if (action=="restore" && length(args)==3L) {
    cat("\nChecking the backup and making a separate copy...\n")
    result <- workspace_restore(args[2],args[3])
    cat("Recovered copy ready. Choose Open a recovered copy to work in it.\n")
  } else stop("Use backup PROJECTS NEW_FOLDER, check BACKUP, restore BACKUP NEW_FOLDER or open RECOVERED.")
  totals <- result$contents
  cat(sprintf("Reviews: %d    Code reviews: %d    Files: %d\n",totals$projects,totals$code,totals$files))
  cat("Backup date (UTC) ",result$created,"\nFolder ",path.expand(args[length(args)]),"\n",sep="")
  invisible(NULL)
}
