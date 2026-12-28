# A backup is a private folder with a complete database snapshot. Only project
# artifacts are eligible. Browser requests select a backup by opaque ID.
snapshot_paths <- function(dir,plan=check_plan(dir)) {
  files <- list.files(dir)
  top <- grep(paste0("^(plan[.]json|recipe[.]json|status[.]json|reviews[.]sqlite3|[1-9][0-9]*[.](txt|pdf)|",
                     "pages-[1-9][0-9]*[.]json|excerpt-[1-9][0-9]*[.]txt|(stage|receipt)-[2-5][.]json)$"),
              files, value=TRUE)
  # Copy only the numbered files in the plan, even when the folder
  # contains unrelated numbered papers left by a manual file operation.
  papers <- plan$papers
  allowed <- c(vapply(papers,function(p) p$file,""),
               paste0("pages-",seq_along(papers),".json"),
               paste0("excerpt-",seq_along(papers),".txt"))
  top <- top[!grepl("^(pages-|excerpt-|[0-9])",top) | top %in% allowed]
  attempts <- grep("^[0-9a-f]{20}$",files,value=TRUE)
  for (id in attempts) {
    path <- file.path(dir,id)
    if (!dir.exists(path) || nzchar(Sys.readlink(path))) stop("Invalid attempt directory.")
    logs <- list.files(path,pattern="^(attempt[.]json|progress[.]jsonl|worker[.]log|requested|STOP)$")
    if (length(logs)) top <- c(top,file.path(id,logs))
  }
  paths <- file.path(dir,top)
  if (any(nzchar(Sys.readlink(paths))) || any(dir.exists(paths)))
    stop("Use regular project files for backups.")
  sort(top,method="radix")
}

copy_parts <- function(src, dest, files) {
  for (subdir in setdiff(unique(dirname(files)),".")) private_dir(file.path(dest,subdir))
  if (!all(file.copy(file.path(src,files),file.path(dest,files))))
    stop("Could not finish copying this project.")
}

part_hashes <- function(dir, files) {
  out <- as.list(vapply(file.path(dir,files),file_hash,"",USE.NAMES=FALSE))
  names(out) <- files
  out
}

verify_database <- function(dir, project, db=file.path(dir,"reviews.sqlite3"), plan=check_plan(dir)) {
  tables <- review_tables(dir,db)
  if ("project_info" %in% tables &&
      !identical(trimws(sqlite(dir,"SELECT project FROM project_info;",TRUE,db)),project))
    stop("Review database belongs to a different project.")
  # A legacy database has neither the counter nor the insert trigger.
  # Never seed a missing counter from a damaged, already upgraded history.
  counted <- "decision_head" %in% tables
  valid <- if (counted) decision_count_sql() else
    "NOT EXISTS (SELECT 1 FROM sqlite_schema WHERE name='count_decision')"
  if (trimws(sqlite(dir,paste0("SELECT ",valid,
      " AND NOT EXISTS (SELECT 1 FROM history GROUP BY target
       HAVING min(revision)!=1 OR max(revision)!=count(*));"),TRUE,db))!="1")
    stop("Incomplete review history. Restore a verified backup.")
  if (any(c("writing","writing_head") %in% tables)) {
    if (!all(c("writing","writing_head") %in% tables) ||
        trimws(sqlite(dir,"SELECT revision=(SELECT count(*) FROM writing)
          FROM writing_head WHERE id=1;",TRUE,db))!="1")
      stop("Incomplete manuscript history. Restore a verified backup.")
    valid <- sqlite(dir,"SELECT count(*)=COALESCE(max(revision),0)
      AND count(*)=sum(CASE WHEN revision>0 AND json_extract(body,'$.revision')=revision
        AND json_array_length(body,'$.doc.blocks')>0 THEN 1 ELSE 0 END)
      FROM writing HAVING count(*)>0;",TRUE,db)
    if (nzchar(trimws(valid)) && trimws(valid)!="1") stop("Incomplete manuscript history.")
  }
  provider_integrity(dir,db,tables)
  if (!check_counts(dir,"reference_history",db,tables))
    stop("A saved reference correction is missing. Restore a verified backup.")
  if ("reference_history" %in% tables)
    check_references(dir,plan,db,batches="library_history" %in% tables,counted=FALSE)
  if (any(c("library_history","library_head") %in% tables)) {
    # 0.0.1.9012 kept no head. Opening adds it, if no library change exists.
    old <- !"library_head" %in% tables && empty_table(dir,"library_history",db) &&
      (!"reference_history" %in% tables || trimws(sqlite(dir,"SELECT count(*) FROM reference_history
        WHERE json_extract(body,'$.batch') IS NOT NULL;",TRUE,db))=="0")
    if (!old && !all(c("library_history","library_head") %in% tables)) stop("Incomplete source library.")
    if (!old) verify_library(dir,plan,db,references="reference_history" %in% tables)
  }
  optional <- intersect(tables,c("conversation","drafts","reference_history","writing","library_history"))
  if (length(optional)) {
    checks <- vapply(optional,function(tbl) paste0("SELECT count(*) FROM ",tbl,
      " WHERE json_extract(body,'$.project') IS NOT ",sql_text(project)),"")
    if (trimws(sqlite(dir,paste0("SELECT ",paste0("(",checks,")",collapse="+"),";"),TRUE,db))!="0")
      stop("A saved record belongs to a different project.")
  }
  if (trimws(sqlite(dir,"PRAGMA integrity_check;",TRUE,db)) != "ok")
    stop("The review database did not pass its integrity check.")
  sql <- paste0("SELECT count(*) FROM history WHERE json_extract(body,'$.project') IS NOT ",
    sql_text(project), " OR json_extract(body,'$.item_id') IS NOT target",
    " OR json_extract(body,'$.revision') IS NOT revision;")
  if (trimws(sqlite(dir,sql,TRUE,db)) != "0") stop("Review history belongs to a different project.")
  bindings <- review_rows(sqlite(dir,"SELECT DISTINCT json_object(
      'project',json_extract(body,'$.project'),'item_id',target,
      'kind',json_extract(body,'$.kind'),'source_version',json_extract(body,'$.source_version'),
      'context',json_extract(body,'$.context'))
      FROM history;",TRUE,db))
  check_decisions(dir,bindings,plan)
  as.integer(trimws(sqlite(dir,"SELECT count(*) FROM history;",TRUE,db)))
}

verify_snapshot <- function(backup) {
  meta <- read_json(file.path(backup,"manifest.json"))
  if (!identical(meta[["format"]],1L) || !valid_id(meta[["project"]]) || !valid_id(meta[["id"]]))
    stop("Unsupported backup format.")
  dir <- file.path(backup,meta$project)
  if (!dir.exists(dir) || nzchar(Sys.readlink(dir))) stop("Missing backup folder.")
  files <- snapshot_paths(dir)
  if (!all(c("plan.json","reviews.sqlite3") %in% files) ||
      !identical(part_hashes(dir,files),meta[["hashes"]])) stop("Backup is incomplete or changed.")
  plan <- check_plan(dir)
  if (!all(vapply(plan$papers,function(p) original_unchanged(dir,p),logical(1))))
    stop("A source is missing or changed.")
  status <- job_status(dir)
  if (!identical(meta[["question"]],plan$question) ||
      !identical(meta[["state"]],status$state)) stop("Backup metadata does not match this project.")
  if (status$state %in% c("running","dispatching")) stop("Cannot restore an active worker.")
  if (plan$schema == 2L) {
    last <- verify_steps(dir, plan)
    if (status$state == "complete" && last != 5L) stop("Completed draft is missing.")
  }
  if (!identical(verify_database(dir,plan$id),meta[["revisions"]])) stop("Review count mismatch.")
  meta
}

# Caller holds the project launch lock through the last checkpoint copy.
snapshot_locked <- function(dir, reason="manual") {
  plan <- check_plan(dir)
  status <- reconcile_job(dir)
  if (status$state == "running") stop("Pause or stop the review before making a backup.")
  if (!file.exists(file.path(dir,"reviews.sqlite3"))) stop("Review database is missing.")
  home <- private_dir(file.path(dirname(dir),"Backups"))
  tmp <- private_dir(tempfile(".pending-",home))
  on.exit(unlink(tmp,recursive=TRUE,expand=FALSE))
  dest <- private_dir(file.path(tmp,plan$id))
  files <- snapshot_paths(dir)
  copy_parts(dir,dest,setdiff(files,"reviews.sqlite3"))
  # VACUUM INTO reads a consistent transaction, including committed WAL pages.
  sqlite(dir,paste0("VACUUM INTO ",sql_text(file.path(dest,"reviews.sqlite3")),";"))
  if (!is.null(plan[["lineage"]])) flow_budget_snapshot(dir,dest)
  meta <- list(format=1L,id=short_id(),project=plan$id,question=plan$question,created=stamp(),
               state=status$state,reason=reason,revisions=verify_database(dest,plan$id),
               hashes=part_hashes(dest,files))
  if (file.exists(file.path(dir,"reviews.jsonl")))
    check_previous_snapshot(dir,review_rows(sqlite(dest,"SELECT body FROM latest;",TRUE)))
  write_json(file.path(tmp,"manifest.json"),meta)
  verify_snapshot(tmp)
  path <- job_path(home,meta$id)
  if (!file.rename(tmp,path)) stop("Could not finish the backup.")
  path
}

backup_project <- function(dir) project_lock(dir, snapshot_locked(dir))

list_backups <- function(root) {
  home <- file.path(root,"Backups")
  ids <- list.files(home,pattern="^[0-9a-f]{20}$")
  rows <- lapply(ids,function(id) tryCatch({
    x <- read_json(file.path(home,id,"manifest.json"))
    if (!identical(x$id,id)) return(NULL)
    x[c("id","question","created","reason","state","revisions")]
  },error=function(e) NULL))
  rows <- Filter(Negate(is.null),rows)
  unname(rows[order(vapply(rows,function(r) r$created,""),decreasing=TRUE)])
}

# Keep a pre-upgrade database even when a project cannot provide a complete
# backup. A database-only copy never appears in the restorable project list.
preserve_reviews <- function(dir,plan,name="before-controls.sqlite3") {
  dest <- file.path(dir,name)
  if (file.exists(dest)) {
    verify_database(dir,plan$id,db=dest)
    return(invisible(TRUE))
  }
  tmp <- tempfile(".before-controls-",dir)
  on.exit(unlink(tmp,expand=FALSE))
  sqlite(dir,paste0("VACUUM INTO ",sql_text(tmp),";"))
  verify_database(dir,plan$id,db=tmp)
  if (!file.rename(tmp,dest)) stop("Unable to preserve the earlier database.")
}

# Commit the rollback reference before creating any new checkpoint files.
# On retry, keep the first copy and check the old bytes again. The active
# database can have a WAL, so compare like-for-like SQLite snapshots.
upgrade_backup <- function(dir, marker) {
  if (!file.exists(marker)) {
    path <- snapshot_locked(dir,"upgrade")
    write_json(marker,list(backup=basename(path)))
    return(basename(path))
  }
  id <- read_json(marker)[["backup"]]
  path <- job_path(file.path(dirname(dir),"Backups"),id)
  meta <- verify_snapshot(path)
  if (!identical(meta$id,id) || !identical(meta$project,basename(dir)) ||
      !identical(meta[["reason"]],"upgrade"))
    stop("The rollback backup does not belong to this upgrade.")
  db <- tempfile("reviewr-upgrade-")
  on.exit(unlink(db,expand=FALSE))
  sqlite(dir,paste0("VACUUM INTO ",sql_text(db),";"))
  files <- setdiff(names(meta$hashes),"reviews.sqlite3")
  if (!identical(meta$hashes[["reviews.sqlite3"]],file_hash(db)) ||
      !identical(meta$hashes[files],part_hashes(dir,files)))
    stop("The project changed during the upgrade. Keep both copies and check the backup.")
  id
}

open_project <- function(dir) project_lock(dir, {
  plan <- check_plan(dir)
  status <- reconcile_job(dir)
  legacy <- plan$schema == 1L
  marker <- file.path(dir,"upgrade-pending.json")
  if (legacy && status$state != "running") {
    if (!file.exists(file.path(dir,"reviews.sqlite3"))) {
      if (file.exists(marker)) stop("Missing database during upgrade. Restore the original backup.")
      init_reviews(dir)
    }
    backup <- upgrade_backup(dir,marker)
    verify_steps(dir,plan,legacy=TRUE)
    plan$schema <- 2L
    plan$rollback <- backup
    write_json(file.path(dir,"plan.json"),plan)
  }
  if (plan$schema==2L && file.exists(marker) && valid_id(plan[["rollback"]]) &&
      identical(read_json(marker)[["backup"]],plan$rollback)) unlink(marker,expand=FALSE)
  if (plan$schema==2L && status$state!="running") {
    last <- verify_steps(dir,plan)
    if (status$state=="complete" && last!=5L) stop("The draft is incomplete. Restore a backup.")
  }
  if (!legacy && file.exists(file.path(dir,"reviews.sqlite3")) &&
      !"reference_history" %in% review_tables(dir)) {
    if (status$state=="running" ||
        !all(vapply(plan$papers,function(p) original_unchanged(dir,p),logical(1)))) {
      preserve_reviews(dir,plan)
    } else snapshot_locked(dir,"upgrade")
  }
  init_reviews(dir)
  invisible(TRUE)
})

# Restore into an unpublished directory. Retain identity on a clean root.
# The UI always creates a new project and rewrites only its local project IDs.
restore_project <- function(backup, root, as_copy=FALSE, original=FALSE) {
  if (original && as_copy) stop("An original backup must keep its project ID.")
  meta <- verify_snapshot(backup)
  root <- private_dir(root)
  id <- if (as_copy) short_id() else meta$project
  dest <- job_path(root,id)
  if (file.exists(dest)) stop("Project already exists. Restore to an empty folder.")
  tmp <- private_dir(tempfile(".restoring-",root))
  on.exit(unlink(tmp,recursive=TRUE,expand=FALSE))
  dir <- private_dir(file.path(tmp,id))
  copy_parts(file.path(backup,meta$project),dir,names(meta$hashes))
  plan <- read_json(file.path(dir,"plan.json"))
  if (!identical(part_hashes(dir,snapshot_paths(dir,plan)),meta$hashes))
    stop("Backup changed during the restore.")
  # A rollback is for the previous application. Do not run migrations, detach
  # shared ledgers, initialize tables, rewrite IDs or regenerate snapshots.
  if (original) {
    if (file.exists(dest) || !file.rename(dir,dest)) stop("Restore destination is unavailable.")
    return(id)
  }
  # A command line restore into an empty folder also needs to stand alone.
  # Keep its project ID but detach the captured ledger from the absent root.
  link <- flow_link(plan)
  if (!as_copy && !is.null(link) && !dir.exists(job_path(root,link$family)) &&
      !allowance_gap(dir))
    plan$restored_from <- meta$id
  if (as_copy) {
    plan$id <- id
    plan$restored_from <- meta$id
    plan$created <- stamp()
    # Old projects can predate optional tables.
    tables <- strsplit(sqlite(dir,"SELECT name FROM sqlite_schema WHERE type='table';",TRUE),
                       "\n",fixed=TRUE)[[1L]]
    sql <- vapply(intersect(c("history","conversation","drafts","reference_history","writing","library_history"),tables),function(tbl)
      paste0("UPDATE ",tbl," SET body=json_set(body,'$.project',",sql_text(id),");"),"")
    if ("conversation" %in% tables)
      sql <- c(sql,paste0("UPDATE conversation SET body=json_set(body,'$.proposal.project',",
        sql_text(id),") WHERE json_type(body,'$.proposal')='object';"))
    if ("project_info" %in% tables)
      sql <- c(sql,paste0("UPDATE project_info SET project=",sql_text(id),";"))
    sqlite(dir,paste0("BEGIN IMMEDIATE;",paste(sql,collapse=" "),"COMMIT;"))
  }
  if (plan$schema == 1L) {
    verify_steps(dir,plan,legacy=TRUE)
    plan$schema <- 2L
  }
  write_json(file.path(dir,"plan.json"),plan)
  check_plan(dir)
  verify_steps(dir,plan)
  if (verify_database(dir,id) != meta$revisions) stop("Restored history differs.")
  init_reviews(dir)
  if (file.exists(dest) || !file.rename(dir,dest)) stop("Restore destination is unavailable.")
  id
}
