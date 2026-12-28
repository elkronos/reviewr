# Some PDF fonts store every hyphen and minus they draw as a soft hyphen, which
# a browser hides. Beside a figure it is the sign, range or compound on the
# printed page. Inside a word it only marks a place to break. One character
# replaces another, so positions still fit. R/writing-tools.R has the same rule.
soft_signs <- function(x) {
  figure <- "(?:\\p{Sc}\\s?)?[.,]?\\p{Nd}"
  gsub(paste0("\u00ad(?=",figure,")|(?<![\\p{L}\\p{M}])\u00ad(?=\\s*",figure,")|",
              "(?<=\\p{Nd})\u00ad(?=\\p{L})"),"-",enc2utf8(x),perl=TRUE)
}

# Only normalize whitespace and typographic apostrophes. Match a single
# occurrence, including overlapping repeats, without losing number boundaries.
locate_quote <- function(page,quote,ambiguous=NULL) {
  fold <- function(x) chartr("\u2019","'",soft_signs(x))
  phrase <- fold(trimws(gsub("[[:space:]]+"," ",quote)))
  text <- fold(page)
  at <- regexpr(phrase,text,fixed=TRUE)[1L]
  if (!nzchar(phrase) || at<1L) return(NULL)
  if (grepl(phrase,substring(text,at+1L),fixed=TRUE)) return(ambiguous)
  end <- at+nchar(phrase)-1L
  left <- substr(text,max(1L,at-40L),at-1L)
  right <- substr(text,end+1L,end+40L)
  has <- function(pattern,value) grepl(paste0("(*UCP)",pattern),value,perl=TRUE)
  if ((has("^\\w",phrase) && has("\\w$",left)) ||
      (has("\\w$",phrase) && has("^\\w",right))) return(NULL)
  if (has("^\\d",phrase) &&
      has("\\d[.,\u00b7\u22c5]?\\s*$",left)) return(NULL)
  # A quotation cannot start just after the sign of its first figure. "Minus"
  # after a number subtracts, and "plus or minus" gives a margin.
  if (has("^(?:\\p{Sc}\\s?)?[.,]?\\d",phrase) &&
      (has("[-+\u2212\u2010-\u2015]\\s*$",left) ||
       has("(?i)(?<!\\w)(?<!\\d )(?<!plus or )(?<!plus/)minus\\s*$",left))) return(NULL)
  if (has("\\d$",phrase) &&
      has("^\\s*([%\u2030\u066a]|[.,\u00b7\u22c5]?\\d)",right)) return(NULL)
  substr(page,at,end)
}

coded_page <- function(paper,pages) {
  code <- paper$coding
  if (is.null(code) || !code$page %in% seq_along(pages)) return(list(pages=pages))
  match_page <- function(page,layout) {
    claim <- locate_quote(page,code$claim$quote,NA_character_)
    finding <- locate_quote(page,code$finding$quote,NA_character_)
    if (anyNA(c(claim,finding))) return(list(ambiguous=TRUE))
    if (is.null(claim) || is.null(finding)) return(NULL)
    list(quote=claim,finding=finding,page=code$page,layout=layout)
  }
  found <- match_page(pages[[code$page]],"layout")
  if (is.null(found) && endsWith(paper$file,".pdf")) {
    # Layout text can interleave two columns. Retry only missing text on
    # the same page. A second reading order cannot settle a duplicate.
    raw <- pdftools::pdf_text(file.path(dir,paper$file),raw=TRUE)[code$page]
    raw <- soft_signs(raw)
    if (!is.na(raw) && nchar(raw)<=limits$characters) {
      candidate <- trimws(gsub("[[:space:]]+"," ",raw))
      found <- match_page(candidate,"reading_order")
      if (!is.null(found$quote)) pages[[code$page]] <- candidate
    }
  }
  if (isTRUE(found$ambiguous)) found <- NULL
  list(pages=pages,matched=found)
}
