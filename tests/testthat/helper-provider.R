session12 <- function(d,cents=100L) {
  if (allowance_view(d)$revision==0) set_allowance(d,cents,0L)
  v <- provider_session()
  provider_connect(d,v)
  v
}

request12 <- function(d,scenario="success",purpose="review",keys="claim-1",ceiling=20L) {
  rows <- provider_choices(d)
  selected <- lapply(keys,function(key) {
    row <- rows[[key]]
    list(key=key,version=row$version,from=0L,to=nchar(row$text))
  })
  list(scenario=scenario,purpose=purpose,selected=selected,ceiling=ceiling)
}

send12 <- function(d,v,x=request12(d)) {
  preview <- provider_preview(d,v,x)
  provider_decide(d,v,preview$request,TRUE)
}
