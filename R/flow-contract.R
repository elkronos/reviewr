# The runner implements one typed, ordered recipe. Inputs, never timestamps,
# define the dependency graph. Templates cannot supply arbitrary functions.
flow_graph <- function() list(
  gather=list(inputs=list(sources="plan.files"),output="pages"),
  screen=list(inputs=list(pages="gather.pages",question="plan.question"),output="matches"),
  extract=list(inputs=list(matches="screen.matches",pages="gather.pages",question="plan.question"),output="evidence"),
  draft=list(inputs=list(evidence="extract.evidence"),output="draft")
)

flow_names <- function() c("Plan","Gather","Screen","Extract","Draft")

flow_runtime <- function() {
  files <- c("run.R","coding.R","limits.json")
  versions <- c("harnessr","pdftools","jsonlite","digest")
  list(format=1L,policy="local-only",client="scripted",r=R.version.string,
       locale=Sys.getlocale("LC_CTYPE"),platform=R.version$platform,
       engineCode=file_hash(system.file("R","harnessr.rdb",package="harnessr",mustWork=TRUE)),
       poppler=pdftools::poppler_config()$version,
       packages=as.list(vapply(versions,function(pkg) as.character(utils::packageVersion(pkg)),"")),
       worker=as.list(vapply(files,function(file) file_hash(assets("worker",file)),"")))
}

flow_contract <- function(plan,runtime=flow_runtime()) {
  graph <- flow_graph()
  items <- list(gather=list(files=plan$papers),
                screen=list(question=plan$question,minimum=workflow_values(plan)$minimum),
                extract=list(question=plan$question),draft=list())
  keys <- list()
  for (key in names(graph)) {
    spec <- graph[[key]]
    deps <- setdiff(sub("[.].*$","",unlist(spec$inputs,use.names=FALSE)),"plan")
    if (!all(deps %in% names(keys))) stop("Unknown or out-of-order workflow input.")
    keys[[key]] <- workflow_version(list(runtime=runtime,step=key,spec=spec,
                                         inputs=items[[key]],parents=keys[deps]))
  }
  list(runtime=runtime,graph=graph,keys=keys)
}

flow_receipts <- function(dir,last) {
  if (last<2L) return(list())
  files <- paste0("receipt-",2:last,".json")
  as.list(vapply(files,function(name) file_hash(file.path(dir,name)),""))
}

flow_link <- function(plan) {
  link <- plan[["lineage"]]
  if (is.null(link)) return(NULL)
  hash <- function(x) is.character(x) && length(x)==1L && !is.na(x) && grepl("^[0-9a-f]{64}$",x)
  invalid <- function() stop("The linked workflow definition is invalid.")
  if (!is.list(link) || !valid_id(link[["parent"]]) || !valid_id(link[["family"]]) ||
      !hash(link[["parentVersion"]]) || !hash(link[["familyVersion"]]) ||
      !hash(link[["contract"]]) || !is.integer(link[["first"]]) ||
      !isTRUE(link[["first"]] %in% 2:5) || !identical(link[["graph"]],flow_graph()) ||
      !is.list(link[["indices"]]) || !is.list(link[["receipts"]])) invalid()
  indices <- unlist(link$indices,use.names=FALSE)
  files <- if (link$first>2L) paste0("receipt-",2:(link$first-1L),".json")
  if (!is.integer(indices) || length(indices)!=length(plan$papers) ||
      !all(indices %in% seq_len(source_limits()$files)) || is.unsorted(indices,strictly=TRUE) ||
      !identical(names(link$receipts),files) || length(link$receipts)!=length(files) ||
      !all(vapply(link$receipts,hash,logical(1)))) invalid()
  link
}

# A stage and its sidecar can be restored together from another attempt.
# Check the hashes committed by the worker as well as the sidecar contents.
flow_check_receipts <- function(dir,old,last) {
  saved <- old[["receipts"]]
  if (is.null(saved) && is.null(old[["pipeline"]])) return(invisible(NULL))
  if (!is.list(saved) || length(saved)>last-1L ||
      (old$state %in% c("complete","paused") && length(saved)!=last-1L) ||
      !identical(saved,flow_receipts(dir,length(saved)+1L)))
    stop("A saved checkpoint no longer matches its attempt. Restore a verified backup.")
}

flow_start <- function(dir,plan,old,last) {
  flow_check_receipts(dir,old,last)
  link <- flow_link(plan)
  contract <- flow_contract(plan)
  if (!is.null(link)) {
    if (last<link$first-1L || (old$state=="planned" && last!=link$first-1L) ||
        !identical(flow_receipts(dir,link$first-1L),link$receipts) ||
        !identical(workflow_version(contract),link$contract))
      stop("The saved workflow or its reused evidence changed. Revise the original again.")
  }
  if (last>=2L && old$state!="planned") {
    if (is.null(old[["pipeline"]])) return(NULL)
    if (!identical(old[["pipeline"]],contract))
      stop("The worker or its dependencies changed. Start a new review.")
  }
  contract
}

flow_family <- function(plan) {
  link <- flow_link(plan)
  if (is.null(link) || !is.null(plan[["restored_from"]]))
    return(list(id=plan$id,version=workflow_version(plan)))
  list(id=link$family,version=link$familyVersion)
}

allowance_gap <- function(dir) "allowance_gap" %in% review_tables(dir)

# Backups, lists and previews still work without the original review.
# Anything that spends or changes the allowance must use allowance_home().
allowance_known <- function(value) tryCatch(value,allowance_unknown=function(e) NULL)

# A family shares one simulated ledger. Copies restored from backup use the
# captured snapshot. Missing ledgers must never silently reset spending.
allowance_home <- function(dir) {
  unknown <- function(text) stop(structure(class=c("allowance_unknown","error","condition"),
                                           list(message=text,call=NULL)))
  plan <- check_plan(dir)
  family <- flow_family(plan)
  home <- dir
  if (family$id!=plan$id) {
    home <- job_path(dirname(dir),family$id)
    if (!file.exists(file.path(home,"plan.json")) || !file.exists(file.path(home,"reviews.sqlite3")) ||
        !identical(workflow_version(check_plan(home)),family$version) ||
        !identical(trimws(sqlite(home,"SELECT project FROM project_info;",TRUE)),family$id))
      unknown("Restore the original review to use its shared allowance.")
    plan <- check_plan(home)
  }
  # A copy can come from a backup made while the original was missing. Its
  # balance was never captured, so it cannot start again from an empty one.
  if (!is.null(plan[["restored_from"]]) && !is.null(plan[["lineage"]]) && allowance_gap(home))
    unknown("This copy was saved while its original review was missing. Its shared balance is unknown, so it cannot make new requests.")
  home
}

flow_budget_snapshot <- function(dir,dest) {
  ledger <- allowance_known(allowance_home(dir))
  if (is.null(ledger)) {
    sqlite(dest,"CREATE TABLE IF NOT EXISTS allowance_gap(id INTEGER PRIMARY KEY CHECK(id=1));")
    return(invisible(NULL))
  }
  if (identical(ledger,dir)) return(invisible(NULL))
  provider_schema(ledger)
  provider_schema(dest)
  path <- file.path(ledger,"reviews.sqlite3")
  sqlite(dest,paste0("ATTACH DATABASE ",sql_text(path)," AS family;
      BEGIN; DROP TABLE IF EXISTS main.allowance_gap; DELETE FROM main.allowance; DELETE FROM main.reservations;
      INSERT INTO main.allowance SELECT * FROM family.allowance;
      INSERT INTO main.reservations SELECT * FROM family.reservations;
      DELETE FROM main.provider_attempts;
      INSERT INTO main.provider_attempts SELECT * FROM family.provider_attempts;
      DELETE FROM main.provider_receipts;
      INSERT INTO main.provider_receipts SELECT * FROM family.provider_receipts;
      UPDATE main.row_counts SET n=(SELECT f.n FROM family.row_counts f WHERE f.name=main.row_counts.name)
        WHERE name IN ('reservations','provider_attempts','provider_receipts');
      COMMIT; DETACH DATABASE family;"))
}

flow_values <- function(plan,values) {
  if (!is.list(values) || !identical(sort(names(values)),sort(names(workflow_defaults()))))
    stop("Use only the reviewed workflow settings.")
  workflow_patch(workflow_defaults(),values,has_uncoded(plan))
}

flow_template <- function(root,id) {
  path <- paste0(job_path(file.path(root,"Workflow templates"),id),".json")
  if (!file.exists(path)) stop("Select a saved template.")
  x <- read_json(path)
  if (!identical(names(x),c("id","name","graph","values","created")) ||
      !identical(id,x$id) || !identical(x$graph,flow_graph()) ||
      !is.character(x$name) || length(x$name)!=1L || !nzchar(trimws(x$name)) ||
      nchar(x$name)>80L || grepl("[[:cntrl:]]",x$name) ||
      !is.character(x$created) || length(x$created)!=1L)
    stop("The template has incompatible steps or inputs.")
  x$values <- flow_values(list(papers=list(list())),x$values)
  x
}

flow_templates <- function(root) {
  ids <- list.files(file.path(root,"Workflow templates"),pattern="^[0-9a-f]{20}[.]json$")
  unname(lapply(ids,function(name) tryCatch(flow_template(root,substr(name,1L,20L)),
                                         error=function(e) NULL)))
}

flow_save_template <- function(dir,version,name) {
  p <- check_plan(dir)
  if (!identical(workflow_version(p),version)) stop("Reopen this workflow before saving a template.")
  if (!is.character(name) || length(name)!=1L || is.na(name) || !nzchar(trimws(name)) ||
      nchar(name)>80L || grepl("[[:cntrl:]]",name)) stop("Give the template a short name.")
  folder <- private_dir(file.path(dirname(dir),"Workflow templates"))
  x <- list(id=short_id(),name=trimws(name),graph=flow_graph(),values=workflow_values(p),created=stamp())
  write_json(paste0(job_path(folder,x$id),".json"),x)
  x
}

flow_source_plan <- function(p,indices,question) {
  idx <- unlist(indices,use.names=FALSE)
  if (!is.numeric(idx) || !length(idx) || !all(idx %in% seq_along(p$papers)) ||
      is.unsorted(idx,strictly=TRUE)) stop("Select at least one source, once, in its original order.")
  if (!is.character(question) || length(question)!=1L || is.na(question) ||
      nchar(trimws(question))<3L || nchar(question)>600L)
    stop("Use a question of 3 to 600 characters.")
  papers <- lapply(seq_along(idx),function(i) {
    item <- p$papers[[idx[i]]]
    item$index <- i
    item$file <- paste0(i,".",tools::file_ext(item$file))
    item
  })
  list(schema=2L,engine=as.character(utils::packageVersion("harnessr")),
       question=trimws(question),papers=papers)
}

flow_preview <- function(dir,version,edit) {
  p <- check_plan(dir)
  old <- job_status(dir)
  if (!identical(version,workflow_version(p)) || old$state!="complete")
    stop("Reopen a completed run to revise it.")
  if (!is.list(edit) || !identical(sort(names(edit)),sort(c("question","indices","values","restart"))))
    stop("The proposed workflow contains unsupported fields.")
  labels <- flow_names()
  restart <- edit[["restart"]]
  if (!is.character(restart) || length(restart)!=1L || !restart %in% c("Auto",labels[-1]))
    stop("Choose a supported restart step.")
  next_plan <- flow_source_plan(p,edit$indices,edit$question)
  indices <- as.integer(unlist(edit$indices,use.names=FALSE))
  values <- flow_values(next_plan,edit$values)
  next_plan$manual <- values$pause
  if (!identical(values,workflow_defaults())) next_plan$settings <- values
  if (verify_steps(dir,p)!=5L) stop("The original draft is incomplete.")
  for (i in indices) if (!original_unchanged(dir,p$papers[[i]]))
    stop("A selected paper changed. Restore it or remove it from this revision.")
  new <- flow_contract(next_plan)
  prior <- old[["pipeline"]]
  known <- !is.null(prior) && identical(prior,flow_contract(p)) &&
    identical(old[["version"]],version) && identical(old[["receipts"]],flow_receipts(dir,5L))
  # Each new run has its own draft and independent review history.
  first <- if (!known) 2L else {
    changed <- which(unlist(new$keys)!=unlist(prior$keys))
    min(c(changed+1L,5L))
  }
  reason <- if (!known) "This run has no matching worker and checkpoint record. Repeat all steps."
    else if (first==2L) "The source list changed. Gather and all dependent steps need new results."
    else if (first==3L) "The question or screening rule changed. Gathered pages still match."
    else "The evidence matches. Create a fresh draft for the new run."
  if (restart!="Auto") {
    at <- match(restart,labels)
    if (at>first) stop("Start at ",labels[first]," or earlier. Later steps depend on it.")
    first <- at
    reason <- paste("You chose to restart at",paste0(restart,"."),"Repeat it and every dependent step.")
  }
  rows <- lapply(2:5,function(i) list(step=labels[i],action=if (i<first) "Reuse" else "Run again"))
  diff <- if (identical(workflow_values(p),values)) list() else settings_diff(workflow_values(p),values)
  family <- flow_family(p)
  budget <- allowance_known(allowance_view(dir))
  link <- list(parent=p$id,parentVersion=version,family=family$id,familyVersion=family$version,
               first=first,graph=new$graph,contract=workflow_version(new),indices=as.list(indices),
               receipts=flow_receipts(dir,first-1L),reason=reason,restart=restart)
  refs <- latest_references(dir)
  list(project=p$id,version=version,edit=edit,plan=next_plan,values=values,link=link,
       references=workflow_version(refs),attempt=old$attempt,
       view=list(rows=rows,reason=reason,diff=diff,previous=p$question,question=next_plan$question,
                 removed=as.list(vapply(p$papers[setdiff(seq_along(p$papers),indices)],function(x) x$name,"")),
                 budget=budget[c("cap","spent","held","remaining","revision")]))
}
