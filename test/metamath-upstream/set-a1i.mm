$( Dependency slice for set.mm theorem a1i. Formal statements and proof
   steps from the Metamath Proof Explorer, with the proof re-encoded in
   compressed form. CC0 public domain dedication.
   https://us.metamath.org/mpeuni/a1i.html $)
$c ( ) -> wff |- $.
$v ph ps $.
wph $f wff ph $.
wps $f wff ps $.
wi $a wff ( ph -> ps ) $.
${ min $e |- ph $.
   maj $e |- ( ph -> ps ) $.
   ax-mp $a |- ps $.
$}
ax-1 $a |- ( ph -> ( ps -> ph ) ) $.
${ a1i.1 $e |- ph $.
   a1i $p |- ( ps -> ph ) $= ( wi ax-1 ax-mp ) ABADCABEF $.
$}
