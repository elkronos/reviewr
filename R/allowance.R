# Offline rehearsal only. Amounts use integer US cents. No provider or network
# client is constructed here. Any unresolved reservation holds new requests.
whole_cents <- function(x, positive=FALSE) {
  if (!is.numeric(x) || length(x)!=1L || !is.finite(x) || x<as.integer(positive) ||
      x!=floor(x) || x>100000000L) stop("Enter a valid amount with at most two decimal places.")
  as.integer(x)
}

allowance_view <- function(dir) {
  dir <- allowance_home(dir)
  provider_integrity(dir)
  raw <- sqlite(dir,"BEGIN;
    SELECT json_object('cap',cap,'revision',revision) FROM allowance WHERE id=1;
    SELECT json_object('request',request,'purpose',purpose,'amount',amount,'cost',cost,
                       'created',created,'settled',settled) FROM reservations ORDER BY rowid DESC;
    COMMIT;",TRUE)
  records <- review_rows(raw)
  settings <- records[[1L]]
  attempts <- records[-1L]
  pending <- Filter(function(r) is.null(r$cost),attempts)
  spent <- sum(vapply(attempts,function(r) if (is.null(r$cost)) 0 else r$cost,numeric(1)))
  held <- sum(vapply(pending,function(r) r$amount,numeric(1)))
  list(mode="offline",provider="Scripted locally",live=FALSE,cap=settings$cap,
       revision=settings$revision,held=held,spent=spent,remaining=max(0,settings$cap-spent-held),
       blocked=length(pending)>0 || spent>=settings$cap,
       pending=pending,requests=length(attempts),recent=utils::head(attempts,5L))
}

set_allowance <- function(dir,cents,revision) {
  dir <- allowance_home(dir)
  provider_integrity(dir)
  cents <- whole_cents(cents)
  revision <- whole_cents(revision)
  success <- sqlite(dir,paste0("BEGIN IMMEDIATE; UPDATE allowance SET cap=",cents,
    ",revision=revision+1 WHERE id=1 AND revision=",revision,
    " AND NOT EXISTS(SELECT 1 FROM reservations WHERE cost IS NULL)",
    " AND ",cents,">=(SELECT coalesce(sum(cost),0) FROM reservations); SELECT changes(); COMMIT;"))
  if (trimws(success)!="1") stop("Reopen spending limits. Resolve pending costs and cover recorded use first.")
  allowance_view(dir)
}

reserve_cost <- function(dir,request,purpose,cents,revision) {
  dir <- allowance_home(dir)
  provider_integrity(dir)
  if (!valid_id(request) || !isTRUE(purpose %in% c("review","chat")))
    stop("Choose a valid simulated request.")
  cents <- whole_cents(cents,TRUE)
  revision <- whole_cents(revision)
  key <- sql_text(request)
  success <- sqlite(dir,paste0("BEGIN IMMEDIATE; INSERT OR IGNORE INTO reservations ",
    "(request,purpose,amount,created) SELECT ",key,",",sql_text(purpose),",",cents,",",
    sql_text(stamp())," FROM allowance WHERE id=1 AND revision=",revision,
    " AND NOT EXISTS(SELECT 1 FROM reservations WHERE cost IS NULL)",
    " AND cap>=",cents,"+(SELECT coalesce(sum(cost),0) FROM reservations);",
    " SELECT count(*) FROM reservations WHERE request=",key," AND amount=",cents,
    " AND purpose=",sql_text(purpose),"; COMMIT;"))
  if (trimws(success)!="1") stop("Request blocked. Check remaining funds, pending costs and current limits.")
  allowance_view(dir)
}

settle_cost <- function(dir,request,cents) {
  dir <- allowance_home(dir)
  provider_integrity(dir)
  if (!valid_id(request)) stop("Select a pending reservation.")
  provider_schema(dir)
  if (nzchar(sqlite(dir,paste0("SELECT request FROM provider_attempts WHERE request=",
                               sql_text(request),";"),TRUE)))
    stop("Use the rehearsal receipt to reconcile this request.")
  cents <- whole_cents(cents)
  key <- sql_text(request)
  # Record the actual amount even if it exceeds the estimate. Any overspend
  # remains visible and prevents another reservation against the same cap.
  success <- sqlite(dir,paste0("BEGIN IMMEDIATE; UPDATE reservations SET cost=",cents,
    ",settled=",sql_text(stamp())," WHERE request=",key," AND cost IS NULL
    AND NOT EXISTS(SELECT 1 FROM provider_attempts WHERE request=",key,");",
    " SELECT count(*) FROM reservations WHERE request=",key," AND cost=",cents,"; COMMIT;"))
  if (trimws(success)!="1") stop("This reservation is missing or already settled for a different amount.")
  allowance_view(dir)
}
