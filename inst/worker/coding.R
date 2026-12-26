# Only normalize whitespace and typographic apostrophes. Return the actual
# matched characters in the PDF, preserving every sign, digit and unit.
locate_quote <- function(page,quote) {
  fold <- function(x) chartr("\u2019","'",enc2utf8(x))
  phrase <- trimws(gsub("[[:space:]]+"," ",quote))
  at <- gregexpr(fold(phrase),fold(page),fixed=TRUE)[[1L]]
  if (length(at)!=1L || at[1L]<1L) return(NULL)
  substr(page,at[1L],at[1L]+nchar(phrase)-1L)
}

coded_page <- function(paper,pages) {
  code <- paper$coding
  if (is.null(code) || !code$page %in% seq_along(pages)) return(list(pages=pages))
  match_page <- function(page,layout) {
    claim <- locate_quote(page,code$claim$quote)
    finding <- locate_quote(page,code$finding$quote)
    if (is.null(claim) || is.null(finding)) return(NULL)
    list(quote=claim,finding=finding,page=code$page,layout=layout)
  }
  found <- match_page(pages[[code$page]],"layout")
  if (is.null(found) && endsWith(paper$file,".pdf")) {
    # Poppler's layout text sometimes interleaves the two columns. Try
    # reading order on the same page. Never search a different page.
    raw <- pdftools::pdf_text(file.path(dir,paper$file),raw=TRUE)[code$page]
    if (!is.na(raw) && nchar(raw)<=limits$characters) {
      candidate <- trimws(gsub("[[:space:]]+"," ",raw))
      found <- match_page(candidate,"reading_order")
      if (!is.null(found)) pages[[code$page]] <- candidate
    }
  }
  list(pages=pages,matched=found)
}
