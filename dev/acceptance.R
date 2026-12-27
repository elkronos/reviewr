# Moderator tools for docs/ACCEPTANCE.md. These worksheets never feed a
# review, a model or an automated result. Run from a clean checkout.
study_forms <- function(revision) {
  sessions <- data.frame(revision=revision, id=c(paste0("R",1:5),paste0("D",1:5)),
    first_time="", experience="", navigation="", setup="")
  tasks <- do.call(rbind,lapply(sessions$id,function(id) {
    work <- if (startsWith(id,"R")) c("support","note","edits","year") else "repair"
    data.frame(revision=revision,id=id,task=c(work,"stop"),seconds="",wrong_turn="",
      help="",completed="",explained="",critical="")
  }))
  list(sessions=sessions,tasks=tasks)
}

study_score <- function(forms,revision) {
  expected <- study_forms(revision)
  read <- function(name,keys) {
    rows <- forms[[name]]
    ref <- expected[[name]]
    key <- function(df) do.call(paste,df[keys])
    if (!identical(names(rows),names(ref)) || anyNA(rows) || nrow(rows)!=nrow(ref) ||
        anyDuplicated(key(rows)) || !setequal(key(rows),key(ref)))
      stop("Missing, repeated or mismatched rows in ",name,". Check the original worksheet.")
    rows <- rows[match(key(ref),key(rows)),]
    rows[] <- lapply(rows,function(x) trimws(as.character(x)))
    rows
  }
  sessions <- read("sessions",c("revision","id"))
  tasks <- read("tasks",c("revision","id","task"))
  critical <- which(nzchar(tasks$critical) & tasks$critical!="none")
  if (length(critical))
    stop("Critical issue at ",paste(tasks$id[critical],tasks$task[critical],collapse=", "),
         ". Stop and investigate before retesting with fresh participants.")
  if (any(sessions=="") || any(tasks=="")) stop("Incomplete worksheets. Keep the study open.")
  if (!all(sessions$first_time=="yes") ||
      !all(sessions$navigation %in% c("pointer","keyboard","screen_reader","touch")) ||
      !any(sessions$navigation %in% c("keyboard","screen_reader")) ||
      !all(sessions$experience %in% c("lower","regular")) || !any(sessions$experience=="lower"))
    stop("Check first-time eligibility, technical experience and access coverage.")
  seconds <- suppressWarnings(as.numeric(tasks$seconds))
  if (!all(is.finite(seconds) & seconds>0) ||
      !all(c(tasks$completed,tasks$explained) %in% c("yes","no")))
    stop("Enter positive times and yes or no for each outcome.")
  ok <- tasks$completed=="yes" & tasks$explained=="yes" & tasks$help=="none"
  group <- ifelse(startsWith(tasks$id,"R"),"research","coding")
  result <- aggregate(list(unaided=as.integer(ok)),list(group=group, task=tasks$task),sum)
  result$target_met <- result$unaided>=4
  result
}

# Prepare disposable local data separately for each participant. Never reuse
# an existing folder when seeding or write to the contributor's projects.
study_project <- function(folder) {
  if (file.exists(folder) || !dir.create(folder,mode="0700")) stop("Choose a new session folder.")
  root <- private_dir(file.path(folder,"projects"))
  dir <- job_path(root,citation_trial(root))
  open_project(dir)
  child <- start_worker(dir,expected="planned")
  child$wait(180000)
  if (child$is_alive()) { child$kill(); stop("The practice review did not finish.") }
  stopifnot(job_status(dir)$state=="complete")
  library_commit(dir,library_preview(dir,list(action="edit",version=library_version(dir),
    reason="Practice catalogue record",indices=1L,fields=list(year="2023"))))
  save <- function(action,...) writing_save(dir,list(project=basename(dir),action=action,
    block="opening",revision=writing_read(dir)$revision,...))
  sentence <- "Harbor gained 73 new visitors per weekend."
  save("edit",from=0,to=0,before="",after=sentence)
  save("cite",from=0,to=nchar(sentence),target="claim-1")
  change <- function(from,to) {
    pos <- regexpr(from,sentence,fixed=TRUE)[1]-1L
    list(from=pos,to=pos+nchar(from),before=from,after=to)
  }
  draft <- save("propose",changes=list(change("gained","recorded"),
    change("new visitors","additional entries")),reason="Distinguish entrances from individuals.")
  stopifnot(length(draft$doc$pending)==2L, library_view(dir)$sources[[1]]$fields$year=="2023")
  stopifnot(file.copy(file.path(dir,"1.pdf"),file.path(folder,"Harbor.pdf")))
  sources <- private_dir(file.path(folder,"practice"))
  grDevices::pdf(file.path(sources,"Replacement.pdf"))
  graphics::plot.new()
  graphics::text(.5,.5,"Harbor Library. Revised edition for practice.")
  grDevices::dev.off()
  paths <- file.path(sources,paste0("Count-",seq_len(80),".txt"))
  for (i in seq_along(paths)) writeLines(paste("Weekend visits reached",700+i,"entries."),paths[i])
  plan <- new_plan(root,"Weekend visits across branches",data.frame(name=basename(paths),datapath=paths))
  stopifnot(job_status(job_path(root,plan))$state=="planned")
  replace_text(file.path(root,"last"),basename(dir))
  writeLines(basename(dir),file.path(folder,"sample"))
  invisible(dir)
}

study_main <- function(args) {
  if (length(args)<2L || !args[1] %in% c("init","score","launch"))
    stop("Use init FOLDER, score FOLDER or launch FOLDER ID PORT. See docs/ACCEPTANCE.md.")
  folder <- args[2]
  if (length(system2("git",c("status","--porcelain"),stdout=TRUE)))
    stop("Use a clean checkout and keep observations outside the repository.")
  revision <- system2("git",c("rev-parse","--verify","HEAD"),stdout=TRUE)
  stopifnot(length(revision)==1L,grepl("^[a-f0-9]{40}$",revision))
  forms <- study_forms(revision)
  filename <- function(name) file.path(folder,paste0(name,".csv"))
  if (args[1]=="init") {
    if (file.exists(folder) || !dir.create(folder,mode="0700")) stop("Choose a new study folder.")
    for (name in names(forms)) write.csv(forms[[name]],filename(name),row.names=FALSE)
    writeLines(revision,file.path(folder,"revision"))
    cat("Blank worksheets for",revision,"\n")
    return(invisible())
  }
  if (!identical(readLines(file.path(folder,"revision")),revision))
    stop("Use the exact checkout that created this study.")
  if (args[1]=="score") {
    for (name in names(forms)) forms[[name]] <- read.csv(filename(name),colClasses="character",
      na.strings=character(),check.names=FALSE,comment.char="")
    result <- study_score(forms,revision)
    print(result,row.names=FALSE)
    if (!all(result$target_met)) stop("At least one task missed the target.")
    cat("Task threshold met. Review accessibility, timing, memory and recovery separately.\n")
    return(invisible())
  }
  if (length(args)!=4L || !args[3] %in% forms$sessions$id ||
      !grepl("^[1-9][0-9]{3,4}$",args[4]) || as.integer(args[4])>65535L)
    stop("Use a worksheet ID and an available local port.")
  options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
  for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
  session <- file.path(folder,args[3])
  if (!file.exists(session)) study_project(session)
  id <- readLines(file.path(session,"sample"))
  root <- file.path(session,"projects")
  stopifnot(length(id)==1L,valid_id(id),file.exists(file.path(root,id,"plan.json")))
  run_reviewr(root,as.integer(args[4]),launch.browser=FALSE)
}

if (sys.nframe()==0L) study_main(commandArgs(TRUE))
