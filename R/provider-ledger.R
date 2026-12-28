# The ledger is shared by a workflow family. A request has exactly one
# reservation. Only the mock adapter and explicit reconciliation may settle it.
ledger_tables <- c("reservations","provider_attempts","provider_receipts")

provider_schema <- function(dir,count=TRUE) {
  # Check first. A lost count must not start again from the rows that remain.
  provider_integrity(dir)
  sqlite(dir,paste0("BEGIN IMMEDIATE; CREATE TABLE IF NOT EXISTS provider_attempts(
    request TEXT PRIMARY KEY, run TEXT NOT NULL, attempt INTEGER NOT NULL,
    project TEXT NOT NULL, scope TEXT NOT NULL, ceiling INTEGER NOT NULL,
    tariff TEXT NOT NULL, state TEXT NOT NULL, UNIQUE(run,attempt));
    CREATE TABLE IF NOT EXISTS provider_receipts(
      request TEXT PRIMARY KEY, proof TEXT NOT NULL);",
    if (count) count_rows_sql(ledger_tables)," COMMIT;"))
  invisible(TRUE)
}

provider_records <- function(home,db=file.path(home,"reviews.sqlite3")) {
  rows <- review_rows(sqlite(home,"SELECT body FROM (
    SELECT a.rowid AS seq,json_object('request',a.request,'run',run,'attempt',attempt,
    'project',project,'scope',scope,'ceiling',ceiling,'tariff',tariff,'state',state,
    'purpose',purpose,'amount',amount,'cost',cost,'created',created,'settled',settled,'proof',t.proof)
    AS body FROM provider_attempts a LEFT JOIN reservations r ON a.request=r.request
    LEFT JOIN provider_receipts t ON a.request=t.request
    UNION ALL SELECT 0,json_object('missing',1) FROM provider_receipts t
      WHERE NOT EXISTS(SELECT 1 FROM provider_attempts a WHERE t.request=a.request))
    ORDER BY seq;",TRUE,db))
  lapply(rows,function(row) {
    proof <- row$proof
    row$proof <- NULL
    if (!identical(proof,provider_digest(row))) stop("An offline receipt is missing or changed.")
    row
  })
}

# Older databases predate both tables. Never reinterpret a damaged pair
# as the older, manually settled simulation.
provider_integrity <- function(dir,db=file.path(dir,"reviews.sqlite3"),tables=review_tables(dir,db)) {
  if (!check_counts(dir,ledger_tables,db,tables))
    stop("A saved request or receipt is missing from the spending record. Restore a verified backup.")
  required <- c("provider_attempts","provider_receipts")
  if (!any(required %in% tables)) return(invisible(TRUE))
  if (!all(required %in% tables)) {
    # 0.0.1.9013 kept no receipts. Opening adds them, if no request exists.
    if (!"provider_attempts" %in% tables || !empty_table(dir,"provider_attempts",db))
      stop("Incomplete provider receipt history.")
    return(invisible(TRUE))
  }
  if (!"reservations" %in% tables) {
    if (trimws(sqlite(dir,"SELECT (SELECT count(*) FROM provider_attempts)+
               (SELECT count(*) FROM provider_receipts);",TRUE,db))!="0")
      stop("Missing reservations for the recorded receipts.")
    return(invisible(TRUE))
  }
  provider_verify(provider_records(dir,db))
}

provider_verify <- function(rows) {
  runs <- list()
  for (r in rows) {
    prev <- runs[[r$run]]
    held <- isTRUE(r$state %in% c("held","timeout"))
    if (!valid_id(r$request) || !valid_id(r$run) || !valid_id(r$project) ||
        !isTRUE(r$purpose %in% c("review","chat")) ||
        !isTRUE(r$state %in% c("held","timeout","complete","failed","reconciled","cancelled")) ||
        !identical(held,is.null(r$cost)) || !identical(held,is.null(r$settled)) ||
        !isTRUE(grepl("^[a-f0-9]{64}$",r$scope)) ||
        !is.integer(r$amount) || !is.integer(r$ceiling) || r$amount<=0 ||
        (!held && (!is.integer(r$cost) || r$cost<0 || r$cost>r$amount)))
      stop("An offline request has an incomplete reservation or receipt.")
    if (is.null(prev)) {
      if (!identical(r$attempt,1L)) stop("Missing initial offline request.")
      spent <- 0L
    } else {
      fields <- c("project","purpose","scope","ceiling","tariff","amount")
      if (!identical(r[fields],prev[fields]) || !identical(prev$state,"failed") ||
          !identical(r$attempt,prev$attempt+1L)) stop("Inconsistent retry history.")
      spent <- prev$spent
    }
    if (spent+r$amount>r$ceiling) stop("Offline request exceeds the run limit.")
    r$spent <- spent+if (held) 0L else r$cost
    runs[[r$run]] <- r
  }
  invisible(runs)
}

provider_ledger <- function(dir) {
  home <- allowance_home(dir)
  provider_schema(home)
  rows <- provider_records(home)
  list(home=home,rows=rows,runs=provider_verify(rows),budget=allowance_view(home))
}

provider_reserve <- function(home,p) {
  # Never treat an existing reservation as permission to send again. The
  # budget, run cap, attempt sequence and approval snapshot must all agree.
  key <- sql_text(p$request)
  run <- sql_text(p$run)
  to_pay <- p$price$maximum
  created <- stamp()
  proof <- provider_digest(list(request=p$request,run=p$run,attempt=p$attempt,project=p$project,
    scope=p$scope,ceiling=p$ceiling,tariff=p$price$tariff,state="held",purpose=p$purpose,
    amount=to_pay,cost=NULL,created=created,settled=NULL))
  result <- sqlite(home,paste0("BEGIN IMMEDIATE;
    INSERT INTO reservations(request,purpose,amount,created)
    SELECT ",key,",",sql_text(p$purpose),",",to_pay,",",sql_text(created),"
    FROM allowance WHERE id=1 AND revision=",p$budget$revision,"
    AND NOT EXISTS(SELECT 1 FROM reservations WHERE cost IS NULL OR request=",key,")
    AND (SELECT count(*) FROM reservations)=",p$budget$requests,"
    AND cap>=",to_pay,"+(SELECT coalesce(sum(cost),0) FROM reservations)
    AND (SELECT count(*) FROM provider_attempts WHERE run=",run,")=",p$attempt-1L,"
    AND ",p$ceiling,">=",to_pay,"+(SELECT coalesce(sum(r.cost),0) FROM reservations r
      JOIN provider_attempts a ON r.request=a.request WHERE a.run=",run,");
    INSERT INTO provider_attempts SELECT ",key,",",run,",",p$attempt,",",sql_text(p$project),",",
    sql_text(p$scope),",",p$ceiling,",",sql_text(p$price$tariff),",'held' WHERE changes()=1;
    INSERT INTO provider_receipts SELECT ",key,",",sql_text(proof)," WHERE changes()=1;
    SELECT changes(); COMMIT;"))
  if (trimws(result)!="1") stop("Reservation blocked. Check pending requests and preview again.")
  invisible(TRUE)
}

provider_receipt <- function(home,id,outcome,cents=NULL) {
  if (!valid_id(id)) stop("Choose an existing request.")
  state <- provider_choice(outcome,c("complete","failed","timeout","reconciled","cancelled"))
  key <- sql_text(id)
  rows <- provider_records(home)
  record <- Filter(function(r) identical(r$request,id),rows)
  if (length(record)!=1L || !is.null(record[[1]]$cost))
    stop("Receipt rejected. Check the request ID and prior settlement.")
  row <- record[[1]]
  row$state <- state
  if (state=="timeout") {
    change <- paste0("UPDATE provider_attempts SET state='timeout'
        WHERE request=",key," AND state='held';")
  } else {
    cents <- whole_cents(cents)
    row$cost <- cents
    row$settled <- stamp()
    from <- if (state=="reconciled") "('held','timeout')" else "('held')"
    change <- paste0("UPDATE reservations SET cost=",cents,",settled=",sql_text(row$settled),
      " WHERE request=",key," AND cost IS NULL AND amount>=",cents,
      " AND EXISTS(SELECT 1 FROM provider_attempts WHERE request=",key," AND state IN ",from,");
      UPDATE provider_attempts SET state=",sql_text(state)," WHERE request=",key," AND changes()=1;")
  }
  result <- sqlite(home,paste0("BEGIN IMMEDIATE;",change,
    " UPDATE provider_receipts SET proof=",sql_text(provider_digest(row)),
    " WHERE request=",key," AND changes()=1; SELECT changes(); COMMIT;"))
  if (trimws(result)!="1") stop("Receipt rejected. Check the request ID, final amount and prior settlement.")
  invisible(TRUE)
}

provider_reconcile <- function(dir,id,cents) {
  home <- allowance_home(dir)
  project_lock(home,{
    records <- provider_ledger(dir)$rows
    pending <- Filter(function(x) identical(x$request,id) && is.null(x$cost),records)
    if (length(pending)!=1L) stop("The request is missing or already reconciled.")
    row <- pending[[1L]]
    # A lost reply can have a scripted receipt. A process interruption
    # without a receipt still needs a human-entered final simulated cost.
    if (row$state=="timeout" && !identical(whole_cents(cents),provider_charge(row$amount)))
      stop("Use the final amount on this scripted receipt.")
    provider_receipt(home,id,"reconciled",cents)
  })
}
