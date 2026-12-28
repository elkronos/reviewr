# Read a *copy* of the Python reader's SQLite store. Keep the original JSON
# records and identities byte for byte. There is no second writer to this store.
archive_dir <- function(root) file.path(root,"Reader archives")

reader_records <- function(path) {
  query <- function(sql) sqlite(dirname(path),sql,readonly=TRUE,db=path)
  if (!file.exists(path) || file.size(path) > 50*1024^2 ||
      trimws(query("PRAGMA integrity_check;")) != "ok")
    stop("Choose a complete reader SQLite backup under 50 MB.")
  if (trimws(query("SELECT count(*) FROM sqlite_schema WHERE type='table'
                   AND name IN ('metadata','history');")) != "2")
    stop("Choose the earlier literature reader's reviews.sqlite3 backup.")
  meta <- query("SELECT json_object('project',project,'store',store_id) FROM metadata;")
  header <- jsonlite::fromJSON(meta,simplifyVector=FALSE)
  if (!is.character(header$project) || !is.character(header$store) ||
      !nzchar(header$store)) stop("Missing reader identity.")
  invalid <- query("SELECT count(*) FROM history,metadata WHERE
    json_extract(record,'$.project') IS NOT metadata.project OR
    json_extract(record,'$.kind') IS NOT kind OR json_extract(record,'$.item_id') IS NOT item_id OR
    json_extract(record,'$.revision') IS NOT revision OR revision < 1 OR
    json_type(record,'$.notes') IS NOT 'text' OR json_type(record,'$.context') IS NOT 'object' OR
    json_type(record,'$.source_version') IS NOT 'text' OR
    coalesce(json_extract(record,'$.status'),'') NOT IN
    ('unreviewed','verified','incorrect','needs_investigation');")
  if (trimws(invalid)!="0") stop("Some reviews have mismatched identities or missing fields.")
  rows <- query("SELECT record FROM history ORDER BY kind,item_id,revision;")
  rows <- strsplit(rows,"\n",fixed=TRUE)[[1]]
  if (length(rows)!=as.integer(query("SELECT count(*) FROM history;")))
    stop("The review rows could not be read safely.")
  current <- query("SELECT record FROM history h WHERE NOT EXISTS
    (SELECT 1 FROM history n WHERE n.kind=h.kind AND n.item_id=h.item_id AND n.revision>h.revision)
    ORDER BY kind,item_id;")
  list(project=header$project,store=header$store,history=rows,
       latest=strsplit(current,"\n",fixed=TRUE)[[1]])
}

# With a write-ahead log, SQLite keeps the newest rows in a second file until
# the reader closes. A browser upload carries only the first file.
reader_logged <- function(path) {
  identical(readBin(path,"raw",20L)[19:20],as.raw(c(2L,2L)))
}

import_reader <- function(root, path) {
  if (!file.exists(path) || file.size(path)<1L ||
      any(file.exists(paste0(path,c("-wal","-journal")))))
    stop("Use a standalone backup from a closed reader.")
  home <- private_dir(archive_dir(root))
  hash <- file_hash(path)
  id <- substr(hash,1L,20L)
  dest <- job_path(home,id)
  if (dir.exists(dest)) {
    existing <- read_json(file.path(dest,"manifest.json"))
    if (!identical(hash,existing$hash)) stop("A different archive already exists.")
    archive_rows(root,id)
    return(id)
  }
  tmp <- private_dir(tempfile(".incoming-",home))
  on.exit(unlink(tmp,recursive=TRUE,expand=FALSE))
  file <- file.path(tmp,"original.sqlite3")
  if (!file.copy(path,file) || !identical(file_hash(file),hash))
    stop("The reader backup changed during the import.")
  data <- reader_records(file)
  for (name in c("history","latest")) {
    out <- file.path(tmp,if (name=="history") "history.jsonl" else "reviews.jsonl")
    replace_text(out,data[[name]])
    if (!identical(readLines(out,encoding="UTF-8"),data[[name]]))
      stop("The imported history differs from the original.")
  }
  meta <- list(id=id,hash=hash,created=stamp(),project=data$project,store=data$store,
               revisions=length(data$history),items=length(data$latest))
  write_json(file.path(tmp,"manifest.json"),meta)
  if (!file.rename(tmp,dest)) stop("Could not save the reader archive.")
  id
}

list_archives <- function(root) {
  home <- archive_dir(root)
  ids <- list.files(home,pattern="^[0-9a-f]{20}$")
  Filter(Negate(is.null),lapply(ids,function(id) tryCatch({
    x <- read_json(file.path(home,id,"manifest.json"))
    list(id=id,project=x$project,revisions=x$revisions,items=x$items,created=x$created)
  }, error=function(e) NULL)))
}

archive_rows <- function(root,id) {
  dir <- job_path(archive_dir(root),id)
  meta <- read_json(file.path(dir,"manifest.json"))
  file <- file.path(dir,"original.sqlite3")
  if (!identical(meta$id,id) || !identical(file_hash(file),meta$hash))
    stop("The original archive has changed.")
  data <- reader_records(file)
  if (!identical(data$history,readLines(file.path(dir,"history.jsonl"),encoding="UTF-8")) ||
      !identical(data$latest,readLines(file.path(dir,"reviews.jsonl"),encoding="UTF-8")))
    stop("The archive differs from the original database.")
  lapply(rev(data$history),function(line) {
    x <- jsonlite::fromJSON(line,simplifyVector=FALSE)
    list(kind=x$kind,id=x$item_id,revision=x$revision,status=x$status,notes=x$notes,
         updated=x$updated_at,reason=x$reason,text=x$context$text,quote=x$context$quote,
         page=x$context$quote_page,result=x$context$result_page)
  })
}

# Only numeric counts and known result labels from user runs reach the browser.
# Patches, prompts, paths, traces and model responses are deliberately excluded.
coding_summary <- function(path) {
  if (!file.exists(path) || file.size(path)>5*1024^2) stop("Choose a result.json under 5 MB.")
  x <- tryCatch(read_json(path),error=function(e) NULL)
  label <- function(v, allowed) if (is.character(v) && length(v)==1L && v %in% allowed) v else "unknown"
  count <- function(n) if (is.numeric(n) && length(n)==1L && is.finite(n) &&
                            n>=0 && n==floor(n)) n else NULL
  if (!is.list(x) || !is.character(x[["run_id"]]) || !is.character(x[["status"]]) ||
      !is.list(x[["rounds"]]) || !("rounds" %in% names(x)) || length(x[["rounds"]])>500L)
    stop("Choose the result.json file from a saved harnessr coding run.")
  states <- c("passed","failed","submitted","budget","guard","stopped","error","denied")
  rows <- lapply(x[["rounds"]],function(r) {
    if (!is.list(r)) stop("Incomplete attempt data.")
    list(round=count(r[["round"]]),step=count(r[["step"]]),verdict=label(r[["verdict"]],states),fails=count(r[["fails"]]))
  })
  list(title="Saved coding run",example=FALSE,status=label(x[["status"]],states),
       steps=count(x[["steps"]]),calls=count(x[["calls"]]),rounds=rows,
       applied=if (is.logical(x[["applied"]]) && length(x[["applied"]])==1L) x[["applied"]] else NULL)
}
