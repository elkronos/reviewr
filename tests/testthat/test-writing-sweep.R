test_that("RV49 local checks preserve split signs, thousands and decimal boundaries", {
  expect_identical(writing_numbers("It fell by \u2212 523 %."),"-523%")
  expect_identical(writing_numbers("There were 1\u202f523 visits."),"1523")
  expect_identical(writing_numbers("About 12\u00b75 kg."),"12.5kg")
  expect_identical(writing_numbers("The range was 12\u201315."),c("12","15"))
  expect_identical(writing_numbers("Values were -4.1 and +4.1."),c("-4.1","+4.1"))
  expect_identical(writing_numbers("About 3.4e-5 mg."),"3.4e-5mg")
  expect_identical(writing_numbers("Change from 450 to 523."),c("450","523"))
})

test_that("RV50 proposal evidence must stay attached and unchanged until acceptance", {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  save("edit",from=0,to=0,before="",after="Visits stayed stable.")
  x <- save("cite",target="finding-2",from=0,to=6)
  y <- save("propose",changes=list(list(from=7,to=13,before="stayed",after="remained")),reason="Clarity")
  id <- y$doc$pending[[1]]$id
  removed <- save("unlink",source="opening",link=x$detail$link$id)
  expect_true(removed$doc$pending[[1]]$conflict)
  expect_error(save("accept",proposal=id),"overlap|evidence")
  save("restore",prior=y$revision)
  src <- file.path(d,"2.txt")
  bytes <- readBin(src,"raw",n=file.size(src))
  touched <- file.info(src)$mtime
  writeBin(charToRaw(sub("320","321",rawToChar(bytes))),src)
  Sys.setFileTime(src,touched)
  expect_error(save("accept",proposal=id),"source|evidence")
  expect_identical(writing_read(d)$doc$blocks[[1]]$text,"Visits stayed stable.")
  expect_true("Source" %in% vapply(writing_checks(d,writing_read(d))$flags,function(x)x$type,""))
  writeBin(bytes,src)
  if (!identical(writing_read(d)$doc,y$doc)) save("restore",prior=y$revision)
  restored <- save("accept",proposal=id)
  expect_equal(restored$doc$blocks[[1]]$text,"Visits remained stable.")
})

test_that("RV51 a lost final revision must not silently roll writing back", {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  for(i in 0:1) writing_save(d,list(project=basename(d),action="edit",block="opening",
    revision=i,from=i,to=i,before="",after="A"))
  expect_identical(writing_read(d)$revision,2L)
  sqlite(d,"DELETE FROM writing WHERE revision=2;")
  expect_error(verify_database(d,basename(d)),"manuscript")
  expect_error(open_project(d),"manuscript")
  expect_error(writing_read(d),"manuscript")
  expect_error(backup_project(d),"manuscript")
  expect_error(writing_export(d,1L),"manuscript")
})

test_that("RV52 an existing review can acquire writing and recover both concurrent drafts", {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  save_review(d,resolve_claim(d,"finding-1"),"verified","Existing judgment",0L)
  sqlite(d,"DROP TABLE writing; DROP TABLE writing_head;")
  open_project(d)
  expect_identical(writing_read(d)$revision,0L)
  expect_identical(get_review(d,"finding-1")$notes,"Existing judgment")
  writing_save(d,list(project=basename(d),action="edit",revision=0,block="opening",
                      from=0,to=0,before="",after="Another window"))
  two <- list(project=basename(d),action="recover",revision=0,copies=list("Local one","Local two"))
  expect_error(writing_save(d,two),"Another window")
  two$revision <- 1L
  recovered <- writing_save(d,two)
  expect_identical(recovered$revision,2L)
  expect_identical(vapply(recovered$doc$blocks,function(b)b$text,""),
                   c("Another window","Local one","Local two"))
  expect_error(writing_save(d,two),"Another window")
  expect_identical(writing_read(d)$revision,2L)
  expect_identical(verify_database(d,basename(d)),1L)
  copy <- job_path(root,restore_project(backup_project(d),root,as_copy=TRUE))
  expect_identical(writing_read(copy)$doc,recovered$doc)
  expect_identical(get_review(copy,"finding-1")$status,"verified")
})

test_that("RV211 powers, dashes, small units and limits stay part of a figure", {
  n <- writing_numbers
  expect_identical(n("2.1 \u00d7 10\u2075 against 2.1 \u00d7 10\u207b\u2078"),c("2.1x10^5","2.1x10^-8"))
  expect_identical(n("10\u2075"),"10^5")
  expect_identical(n("It fell \u20135.2%."),"-5.2%")
  expect_identical(n("12\u201315 mg"),c("12","15mg"))
  expect_identical(n("12 \u2013 15 mg"),c("12","15mg"))
  expect_identical(n("5 mg\u20137 mg and 5%\u20137%"),c("5mg","7mg","5%","7%"))
  expect_identical(n("5 \u00b5g"),n("5 \u03bcg"))
  expect_identical(n("5 mL per hour"),"5mL/h")
  expect_identical(n("5 mg kg\u207b\u00b9 h\u207b\u00b9"),"5mg/kg/h")
  expect_identical(n("In 2019 450 visits, and 1 523 more"),c("2019","450","1523"))
  expect_identical(n("Five hosts, 5 hosts and 5 dogs"),"5")
  differs <- function(a,b) length(passage_checks(a,b))>0L
  pairs <- list(c("5 \u00b5g","5 ng"),c("5 mmol/L","5 \u00b5mol/L"),c("38 \u00b0C","38 \u00b0F"),
    c("5 h","5 d"),c("5 million","5 billion"),c("5 million","5"),c("5 mL/h","5 mL"),
    c("5 kPa","5 MPa"),c("5 mg/kg/h","5 mg/kg"),c("\u20135.2%","5.2%"),c("10\u2075","10\u2078"))
  for (p in pairs) {
    expect_true(differs(p[1],p[2]),info=paste(p,collapse=" / "))
    expect_false(differs(p[1],p[1]),info=p[1])
  }
  # A middle dot multiplies, one character can hold a temperature unit and a
  # negative power divides.
  pairs <- list(c("2.1\u00b710\u2075","2.1\u00b710\u2078"),c("2 \u22c5 10\u2075","2 \u22c5 10\u2078"),
    c("38\u2103","38\u2109"),c("38 \u00baC","38 \u00baF"),c("5 kg m\u207b\u00b2","5 kg m\u207b\u00b3"),
    c("a 5-mg dose","a 5-\u00b5g dose"),c("5 U","5 kU"),c("5 pM","5 fM"),c("5 GB","5 MB"))
  for (p in pairs) {
    expect_true(differs(p[1],p[2]),info=paste(p,collapse=" / "))
    expect_false(differs(p[1],p[1]),info=p[1])
  }
  same <- list(c("38\u2103","38 \u00b0C"),c("5 kg m\u207b\u00b2","5 kg/m\u00b2"),c("5 mg per day","5 mg/d"),
    c("5 \u20137 mg","5\u20137 mg"),c("a 30-day stay","30 days"),c("2.1\u00b710\u2075","2.1 \u00d7 10\u2075"))
  for (p in same) expect_false(differs(p[1],p[2]),info=paste(p,collapse=" / "))
  # Written names count as units, and so does a currency.
  pairs <- list(c("5 grams","5 kilograms"),c("5 litres","5 millilitres"),c("38 degrees C","38 degrees F"),
    c("5 miles","5 meters"),c("a 5-fold rise","5"),c("minus 5","5"),c("\u00a35","$5"),c("5 EUR","$5"))
  for (p in pairs) {
    expect_true(differs(p[1],p[2]),info=paste(p,collapse=" / "))
    expect_false(differs(p[1],p[1]),info=p[1])
  }
  same <- list(c("5 kilograms","5 kg"),c("5 mcg","5 \u00b5g"),c("2-yr","2 yrs"),c("5 liters","5 L"),c("5 mm Hg","5 mmHg"),c("38 degrees Celsius","38 \u00b0C"),
    c("minus 5","\u22125"),c("$450","450 dollars"),c("USD 5","$5"))
  for (p in same) expect_false(differs(p[1],p[2]),info=paste(p,collapse=" / "))
  sign <- function(a,b) "Sign" %in% vapply(passage_checks(a,b),function(x) x$type,"")
  expect_true(sign("p < 0.05","p > 0.05"))
  expect_true(sign("n \u2265 30","n \u2264 30"))
  expect_true(sign("n \u2a7e 30","n \u2a7d 30"))
  expect_false(sign("p < 0.05","p<0.05"))
  expect_false(sign("p < 0.05","p was below 0.05"))
})

test_that("RV243 a soft hyphen before a figure is read as its minus sign", {
  # Reviews saved by an earlier build still hold the original character.
  quote <- "Visits changed by \u00ad0.41 points over a 12\u00ad15 week period in the week\u00adend trial."
  expect_identical(writing_numbers(quote),c("-0.41","12","15wk"))
  expect_identical(writing_numbers("It changed by \u00ad 0.41 points."),"-0.41")
  expect_identical(writing_numbers("A 12\u00adweek period."),"12wk")
  types <- function(text) vapply(passage_checks(text,quote),function(x) x$type,"")
  expect_identical(types("Visits changed by 0.41 points."),"Sign")
  expect_length(types("Visits changed by -0.41 points."),0L)
  expect_length(types("The authors wrote \"changed by -0.41 points\"."),0L)
  expect_true("Quote" %in% types("The authors wrote \"changed by 0.41 points\"."))
  expect_identical(unname(writing_limits("a change < \u00ad0.5 points")),"-0.5")
  # Typing straight after the sign's figure changes that figure.
  expect_true(writing_joined("by \u00ad0.41",4L))
})
