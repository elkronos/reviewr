preview11 <- function(d,action,...,reason="Private explanation") {
  library_preview(d,list(action=action,version=library_version(d),reason=reason,...))
}
link11 <- function(d,target="claim-2",source=1L,quote="sample. 1/2 HARBOR LIBRARY",
                   kind="passage",field="",value="",unit="",occurrence=1L) {
  preview11(d,"link",target=target,source=source,quote=quote,occurrence=occurrence,
            kind=kind,field=field,value=value,unit=unit)
}
undo11 <- function(d) library_commit(d,preview11(d,"undo",undo=library_view(d)$undo))
