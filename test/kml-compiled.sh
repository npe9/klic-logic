#!/bin/sh
# Usage: sh test/kml-compiled.sh /absolute/path/to/klic /absolute/path/to/kmlc
set -eu
cd "$(dirname "$0")/.."
root=$PWD
compiler=$1
kmlc=$2
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM
cp src/term.kl1 src/subst.kl1 src/kml_integer.kl1 src/kml_string.kl1 src/kml_table.kl1 src/kml_eval.kl1 src/kml_runtime.kl1 \
   test/kml-cases.kl1 test/kml-emit-main.kl1 test/kml-compiled-main.kl1 "$scratch/"
cd "$scratch"
strict="$root/tools/klic-strict.sh"
"$strict" "$compiler" -o fixture kml-cases.kl1 kml-emit-main.kl1
for name in effects failed_match uncaught checked_refs checked_exceptions checked_datatypes checked_exact checked_exact_patterns checked_strings checked_tables optimized unbound_before_sequence; do
    printf '%s.\n' "$name" > name.in
    ./fixture < name.in > expression.in
    "$kmlc" < expression.in > kml-program.kl1
    # Force a rebuild when a fixture changes the generated module within the
    # same filesystem timestamp interval.
    rm -f kml-program.c kml-program.ext kml-program.o
    "$strict" "$compiler" -o compiled term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_eval.kl1 kml_runtime.kl1 \
        kml-program.kl1 kml-cases.kl1 kml-compiled-main.kl1
    actual=$(./compiled < name.in)
    if [ "$actual" != 'ok   kml-compiled' ]; then
        printf '%s\n' "$actual" >&2
        exit 1
    fi
    printf 'ok   kml-compiled-%s\n' "$name"
done

if printf '%s\n' 'checked(let(r,ref(lambda(x,var(x))),seq(assign(var(r),lambda(y,literal(1))),apply(deref(var(r)),literal(true))))).' |
    "$kmlc" > rejected.kl1 2> rejected.err; then
    printf 'FAIL kmlc accepted an unsound reference program\n' >&2
    exit 1
fi
test ! -s rejected.kl1
grep -q 'kmlc: type checking failed: type_mismatch' rejected.err
printf 'ok   kml-checked-value-restriction\n'

if printf '%s\n' 'checked(match(literal(true),[arm(literal(true),literal(1))])).' |
    "$kmlc" > rejected.kl1 2> rejected.err; then
    printf 'FAIL kmlc accepted an incomplete match\n' >&2
    exit 1
fi
test ! -s rejected.kl1
grep -q 'nonexhaustive_match(a(bool))' rejected.err
printf 'ok   kml-checked-exhaustiveness\n'

source_agrees() {
    printf '%s\n' "$2" | "$kmlc" source > source.kl1
    printf '%s\n' "$3" | "$kmlc" > ast.kl1
    diff -u ast.kl1 source.kl1
    printf 'ok   kml-source-%s\n' "$1"
}

source_agrees references 'let r = ref 13 in r := !r + 2 * 3; !r' \
    'checked(let(r,ref(exact_integer("13")),seq(assign(var(r),exact_binary(add,deref(var(r)),exact_binary(multiply,exact_integer("2"),exact_integer("3")))),deref(var(r))))).'
source_agrees functions 'let rec id x = x in (fun f -> f (id (-1))) (fun y -> y)' \
    'checked(let_rec(id,x,var(x),apply(lambda(f,apply(var(f),apply(var(id),exact_integer("-1")))),lambda(y,var(y))))).'
source_agrees handler 'fun e -> try raise e with x -> "caught"' \
    'checked(lambda(e,handle(raise(var(e)),x,literal("caught")))).'
source_agrees arithmetic '9999999999999999999999 - 2 - 1' \
    'checked(exact_binary(subtract,exact_binary(subtract,exact_integer("9999999999999999999999"),exact_integer("2")),exact_integer("1"))).'

source_rejects() {
    if printf '%s\n' "$1" | "$kmlc" source > rejected.kl1 2> rejected.err; then
        printf 'FAIL kmlc accepted %s\n' "$1" >&2
        exit 1
    fi
    test ! -s rejected.kl1
    grep -Fq "$2" rejected.err
}

source_rejects 'let x = 1' 'parse(10,expected(in,eof))'
source_rejects 'fun x 1' 'parse(6,expected(arrow,integer([49])))'
source_rejects '1)' 'parse(1,expected(end_of_source,symbol(41)))'
source_rejects '@' 'lex(0,invalid_byte(64))'
source_rejects 'true + 1' 'type_mismatch'
printf 'ok   kml-source-rejections\n'

source_agrees datatype "datatype option('a) = None | Some('a);;
    match Some(Some(true)) with | Some(Some(x)) -> x | Some(None) -> false | None -> false" \
    "checked([datatype(option,1,[constructor('None',[]),constructor('Some',[v(0)])])],match(ctor('Some',[ctor('Some',[literal(true)])]),[arm(ctor('Some',[ctor('Some',[bind(x)])]),var(x)),arm(ctor('Some',[ctor('None',[])]),literal(false)),arm(ctor('None',[]),literal(false))]))."
source_agrees exception 'exception Failed(string);; try raise Failed("bad") with e -> match e with Failed(s) -> s | _ -> "other"' \
    "checked([exception('Failed',[a(string)])],handle(raise(ctor('Failed',[literal(\"bad\")])),e,match(var(e),[arm(ctor('Failed',[bind(s)]),var(s)),arm(wildcard,literal(\"other\"))])))."
source_rejects 'datatype option = None | Some(bool);; match Some(true) with Some(x) -> x' 'nonexhaustive_match'
source_rejects 'datatype option = None | Some(bool);; Some()' 'constructor_arity'
source_rejects "datatype option('a) = Some('b);; ()" 'unknown_type_parameter'
source_rejects "datatype option('a,'a) = Some('a);; ()" 'duplicate_type_parameter'
printf 'ok   kml-source-declaration-rejections\n'

source_agrees exact_patterns 'match -123456789012345678901234567890 with
    0 -> "wrong" | -000123456789012345678901234567890 -> "matched" | _ -> "wrong"' \
    'checked(match(exact_integer("-123456789012345678901234567890"),[arm(exact_integer("0"),literal("wrong")),arm(exact_integer("-000123456789012345678901234567890"),literal("matched")),arm(wildcard,literal("wrong"))])).'
source_rejects 'match 0 with 0 -> true' 'nonexhaustive_match(a(exact_int))'
source_rejects 'match true with 0 -> true | _ -> false' 'type_mismatch'
printf 'ok   kml-source-exact-pattern-rejections\n'

kernel='structure(kernel,thm,a(bool),[export(axiom,abstract,literal(true)),export(conclusion,s(arrow,[abstract,a(bool)]),lambda(t,var(t)))])'
printf 'sealed([], [%s], apply(var(qualified(kernel,conclusion)),var(qualified(kernel,axiom)))).\n' "$kernel" |
    "$kmlc" > kml-program.kl1
cat > sealed-main.kl1 <<'KL1'
:- module main.

main :- true | kml_program:run(Result), report(Result).

report(ok(true)) :- true |
    klicio:klicio([stdout(normal(Out))]), term:text("ok   kml-sealed", Out, [nl,fflush(_)]).
otherwise.
report(_) :- true | unix:exit(1).
KL1
rm -f kml-program.c kml-program.ext kml-program.o
"$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
test "$(./sealed)" = 'ok   kml-sealed'
printf 'ok   kml-sealed\n'

sealed_rejects() {
    if printf '%s\n' "$1" | "$kmlc" > rejected.kl1 2> rejected.err; then
        printf 'FAIL kmlc accepted %s\n' "$1" >&2
        exit 1
    fi
    test ! -s rejected.kl1
    grep -Fq "$2" rejected.err
}

sealed_rejects "sealed([], [$kernel], apply(var(qualified(kernel,conclusion)),literal(true)))." 'type_mismatch'
sealed_rejects "sealed([], [$kernel], match(var(qualified(kernel,axiom)),[arm(literal(true),literal(true)),arm(wildcard,literal(false))]))." 'type_mismatch'
sealed_rejects "sealed([], [$kernel,structure(other,thm,a(bool),[export(axiom,abstract,literal(false))])], apply(var(qualified(kernel,conclusion)),var(qualified(other,axiom))))." 'a(opaque(other,thm))'
sealed_rejects 'sealed([], [structure(k,thm,a(bool),[export(theorem,abstract,literal(unit))])],literal(unit)).' 'export_mismatch'
sealed_rejects 'sealed([], [structure(k,thm,a(bool),[export(leak,abstract,var(private))])],literal(unit)).' 'unbound(private)'
sealed_rejects "sealed([], [$kernel], var(qualified(kernel,private)))." 'unbound(qualified(kernel,private))'
sealed_rejects "sealed([], [$kernel,$kernel],literal(unit))." 'duplicate_structure(kernel)'
sealed_rejects 'sealed([], [structure(k,thm,a(bool),[export(x,abstract,literal(true)),export(x,abstract,literal(false))])],literal(unit)).' 'duplicate_export'
sealed_rejects 'sealed([datatype(rep,0,[constructor(raw,[])])],[structure(k,thm,a(rep),[export(use,s(arrow,[abstract,a(unit)]),lambda(x,literal(unit)))])],apply(var(qualified(k,use)),ctor(raw,[]))).' 'type_mismatch'
printf 'ok   kml-sealed-rejections\n'

signature_source='signature KERNEL = sig
    type thm;
    val conclusion : thm -> bool;
    val axiom : thm;
end;;'
structure_source='structure Kernel :> KERNEL = struct
    type thm = bool;;
    let axiom = true;;
    let conclusion = fun t -> t;;
end;;'
printf '%s\n' "$signature_source" "$structure_source" 'Kernel.conclusion Kernel.axiom' |
    "$kmlc" source > kml-program.kl1
rm -f kml-program.c kml-program.ext kml-program.o
"$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
test "$(./sealed)" = 'ok   kml-sealed'
printf 'ok   kml-source-sealed\n'

source_rejects "$signature_source $structure_source Kernel.conclusion true" 'type_mismatch'
source_rejects "$signature_source $structure_source Kernel.private" 'unbound(qualified('
source_rejects "$signature_source $structure_source
    structure Other :> KERNEL = struct
        type thm = bool;;
        let axiom = false;;
        let conclusion = fun t -> t;;
    end;; Kernel.conclusion Other.axiom" 'opaque('
source_rejects "$signature_source structure Kernel :> KERNEL = struct
    type thm = bool;; let axiom = true;; end;; ()" 'missing_export(conclusion)'
source_rejects "$signature_source structure Kernel :> KERNEL = struct
    type thm = bool;; let wrong = true;; end;; ()" 'unexpected_export(wrong)'
source_rejects 'structure Kernel :> MISSING = struct type thm = bool;; end;; ()' 'unknown_signature'
source_rejects "$signature_source $signature_source ()" 'duplicate_signature'
printf 'ok   kml-source-sealed-rejections\n'

counter_source='signature COUNTER = sig
    type snapshot;
    val write : bool -> unit;
    val read : unit -> snapshot;
    val observe : snapshot -> bool;
end;;
structure Counter :> COUNTER = struct
    type snapshot = bool;;
    local cell = ref false;;
    let write = fun x -> cell := x;;
    let read = fun ignored -> !cell;;
    let observe = fun x -> x;;
end;;'
printf '%s\n' "$counter_source" 'Counter.write true; Counter.observe (Counter.read ())' |
    "$kmlc" source > kml-program.kl1
rm -f kml-program.c kml-program.ext kml-program.o
"$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
test "$(./sealed)" = 'ok   kml-sealed'
printf 'ok   kml-source-shared-private-state\n'

source_rejects "$counter_source Counter.cell" 'unbound(qualified('
source_rejects "$counter_source Counter.observe true" 'type_mismatch'
source_rejects 'signature S = sig type t; val x : bool -> bool; val y : unit -> unit; end;;
    structure M :> S = struct type t = bool;;
        local cell = ref (fun x -> x);;
        let x = !cell;;
        let y = !cell;;
    end;; ()' 'export_mismatch'
source_rejects 'signature S = sig type t; val x : t; end;;
    structure M :> S = struct type t = bool;; local x = false;; let x = true;; end;; ()' 'duplicate_local(x)'
printf 'ok   kml-source-private-rejections\n'

poly_signature="signature S = sig type t;
    val make : t;
    val pick : forall ('a, 'b) 'a -> 'b -> 'a;
    val use : forall ('a) 'a -> t -> 'a;
end;;"
poly_structure='structure M :> S = struct type t = bool;;
    let make = true;;
    let pick = fun x -> fun y -> x;;
    let use = fun x -> fun t -> pick x t;;
end;;'
printf '%s\n' "$poly_signature" "$poly_structure" 'M.pick () false; M.use true M.make' |
    "$kmlc" source > kml-program.kl1
rm -f kml-program.c kml-program.ext kml-program.o
"$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
test "$(./sealed)" = 'ok   kml-sealed'
printf 'ok   kml-source-polymorphic-signature\n'

poly_id="signature ID = sig type t; val id : forall ('a) 'a -> 'a; end;;"
source_rejects "$poly_id structure M :> ID = struct type t = bool;;
    let id = fun x -> true;; end;; ()" 'type_mismatch'
source_rejects "$poly_id structure M :> ID = struct type t = bool;;
    let id = (fun h -> h) (fun x -> x);; end;; ()" 'polymorphic_value_restriction'
source_rejects "$poly_id structure M :> ID = struct type t = bool;;
    local cell = ref (fun x -> x);; let id = fun x -> (!cell) x;; end;; ()" 'polymorphic_reference_escape'
source_rejects "$poly_signature $poly_structure M.use true true" 'type_mismatch'
printf 'ok   kml-source-polymorphic-rejections\n'

private_signature='signature S = sig type t; val make : t; val read : t -> bool; end;;'
private_structure='structure M :> S = struct
    type t = hidden;;
    datatype hidden = Hidden(bool);;
    let make = Hidden(true);;
    let read = fun x -> match x with Hidden(y) -> y;;
end;;'
run_sealed_source() {
    printf '%s\n' "$1" | "$kmlc" source > kml-program.kl1
    rm -f kml-program.c kml-program.ext kml-program.o
    "$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
    test "$(./sealed)" = 'ok   kml-sealed'
}
run_sealed_source "$private_signature $private_structure M.read M.make"
printf 'ok   kml-source-private-datatype\n'

run_sealed_source 'signature PRODUCER = sig type t; val problem : exception; end;;
    structure A :> PRODUCER = struct type t = unit;;
        exception Oops(unit);; let problem = Oops(());;
    end;;
    signature CONSUMER = sig type t; val check : exception -> bool; end;;
    structure B :> CONSUMER = struct type t = unit;;
        exception Oops(bool);;
        let check = fun e -> match e with Oops(x) -> x | _ -> true;;
    end;; B.check A.problem'
printf 'ok   kml-source-private-exception-identity\n'

source_rejects "$private_signature $private_structure M.read (Hidden(true))" 'unknown_constructor'
source_rejects "$private_signature $private_structure match M.make with Hidden(x) -> x | _ -> false" 'unknown_constructor'
source_rejects "signature S = sig type t; val make : leak; end;;
    structure M :> S = struct type t = leak;; datatype leak = Leak;; let make = Leak;; end;; ()" 'invalid_export_type'
printf 'ok   kml-source-private-type-rejections\n'

printf '%s\n' 'sealed([], [structure(m,t,a(rep),[
    private_declaration(datatype(rep,0,[constructor(secret,[])])),
    export(read,a(bool),let(ctor(secret,[]),literal(true),
        let(ctor(private_constructor(m,secret),[]),literal(unit),var(ctor(secret,[])))))
    ])],var(qualified(m,read))).' | "$kmlc" > kml-program.kl1
rm -f kml-program.c kml-program.ext kml-program.o
"$strict" "$compiler" -o sealed term.kl1 subst.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_runtime.kl1 kml-program.kl1 sealed-main.kl1
test "$(./sealed)" = 'ok   kml-sealed'
printf 'ok   kml-private-constructor-rewrite-preserves-bindings\n'

run_sealed_source 'match "café" ^ "!" with "café!" -> ("café!" == ("café" ^ "!")) | _ -> false'
printf 'ok   kml-source-portable-strings\n'
source_rejects '"str" ^ 1' 'type_mismatch'
source_rejects '"str" == false' 'type_mismatch'
sealed_rejects 'checked(text_literal([256])).' 'invalid_string'
printf 'ok   kml-string-rejections\n'

run_sealed_source 'let empty = Table.empty() in
    let unused = Table.put(empty,"bool",false) in
    let first = Table.put(empty,"item","initial") in
    let second = Table.put(first,"item","replacement") in
    let third = Table.remove(second,"item") in
    match Table.get(third,"item") with
        Table.Found(_) -> false
      | Table.Missing -> (match Table.get(first,"item") with
            Table.Missing -> false
          | Table.Found(s) -> s == "initial")'
printf 'ok   kml-source-persistent-tables\n'
source_rejects 'Table.put(Table.empty(), true, ())' 'type_mismatch'
source_rejects 'Table.put(Table.put(Table.empty(),"a",false),"b",())' 'type_mismatch'
source_rejects 'match Table.get(Table.empty(),"x") with Table.Found(x) -> x' 'nonexhaustive_match'
printf 'ok   kml-table-rejections\n'

lf=$(cat "$root/src/lf.kml")
for fixture in dependent signature eta; do
    run_sealed_source "$lf
$(cat "$root/test/lf/$fixture.kml")"
done
printf 'ok   lf-dependent-types\n'

hol=$(cat "$root/src/hol_kernel.kml")
run_sealed_source "$hol
    match Hol.refl (Abstract(Bool,Bound(Zero))) with
    | Rejected -> false
    | Accepted(th) -> (match Hol.hypotheses th with
        | NoHypotheses -> (match Hol.conclusion th with
            | Equal(Abstract(Bool,Bound(Zero)),Abstract(Bool,Bound(Zero))) -> true
            | _ -> false)
        | _ -> false)"
run_sealed_source "$hol
    match Hol.refl (Apply(Truth,Truth)) with
    | Accepted(_) -> false
    | Rejected -> (match Hol.refl (Abstract(Bool,Bound(Succ(Zero)))) with
        | Accepted(_) -> false
        | Rejected -> (match Hol.assume Truth with
            | Rejected -> false
            | Accepted(th) -> (match Hol.hypotheses th with
                | Hypothesis(Truth,NoHypotheses) -> true
                | _ -> false)))"
source_rejects "$hol Hol.conclusion (Theorem(NoHypotheses,Truth))" 'unknown_constructor'
source_rejects "$hol Hol.conclusion Truth" 'type_mismatch'
printf 'ok   hol-kernel-sealing-and-reflexivity\n'

run_sealed_source "$hol
    let p = Free(\"p\",Bool) in
    match Hol.assume p with
    | Rejected -> false
    | Accepted(h) ->
        let closed = Hol.deduct_antisym h h in
        (match Hol.hypotheses closed with
         | NoHypotheses -> (match Hol.sym closed with
            | Accepted(s) -> (match Hol.trans closed s with
                | Accepted(t) -> (match Hol.eq_mp t h with
                    | Accepted(fact) -> (match Hol.hypotheses fact with
                        | Hypothesis(Free(\"p\",Bool),NoHypotheses) -> true
                        | _ -> false)
                    | Rejected -> false)
                | Rejected -> false)
            | Rejected -> false)
         | _ -> false)"
run_sealed_source "$hol
    match Hol.refl (Abstract(Bool,Bound(Zero))) with
    | Rejected -> false
    | Accepted(f) -> (match Hol.refl Truth with
        | Rejected -> false
        | Accepted(t) -> (match Hol.mk_comb f t with
            | Rejected -> false
            | Accepted(result) -> (match Hol.conclusion result with
                | Equal(Apply(Abstract(Bool,Bound(Zero)),Truth),
                        Apply(Abstract(Bool,Bound(Zero)),Truth)) ->
                    (match Hol.trans f t with
                    | Rejected -> (match Hol.mk_comb t t with Rejected -> true | _ -> false)
                    | _ -> false)
                | _ -> false)))"
run_sealed_source "$hol
    let partial = Apply(EqualityOperator(Bool),Truth) in
    let body = Apply(Bound(Zero),Truth) in
    let redex = Apply(Abstract(Arrow(Bool,Bool),body),partial) in
    match Hol.beta redex with
    | Accepted(th) -> (match Hol.conclusion th with
        | Equal(_,Equal(Truth,Truth)) ->
            (let a = TypeVar(\"A\") in
             match Hol.apply (Apply(EqualityOperator(a),Truth)) Truth with
             | Rejected -> true
             | Accepted(_) -> false)
        | _ -> false)
    | Rejected -> false"
printf 'ok   hol-kernel-equality-rules\n'

run_sealed_source "$hol
    let x = Free(\"x\",Bool) in
    let redex = Apply(Abstract(Bool,Abstract(Bool,Equal(Bound(Succ(Zero)),Bound(Zero)))),x) in
    match Hol.beta redex with
    | Rejected -> false
    | Accepted(th) -> (match Hol.conclusion th with
        | Equal(_,Abstract(Bool,Equal(Free(\"x\",Bool),Bound(Zero)))) ->
            (match Hol.abs x th with
             | Rejected -> false
             | Accepted(abs_th) -> (match Hol.conclusion abs_th with
                | Equal(_,Abstract(Bool,Abstract(Bool,Equal(Bound(Succ(Zero)),Bound(Zero))))) -> true
                | _ -> false))
        | _ -> false)"
run_sealed_source "$hol
    let x = Free(\"x\",Bool) in
    match Hol.assume (Equal(x,x)) with
    | Rejected -> false
    | Accepted(th) -> (match Hol.abs x th with
        | Accepted(_) -> false
        | Rejected -> (match Hol.beta (Apply(Abstract(Bool,Bound(Zero)),Bound(Zero))) with
            | Accepted(_) -> false
            | Rejected -> true))"
printf 'ok   hol-kernel-binder-rules\n'

run_sealed_source "$hol
    let x = Free(\"x\",Bool) in
    let y = Free(\"y\",Bool) in
    let substitutions = ReplaceTerm(x,y,ReplaceTerm(y,Truth,NoTerms)) in
    match Hol.refl (Abstract(Bool,Equal(x,y))) with
    | Rejected -> false
    | Accepted(th) -> (match Hol.inst substitutions th with
        | Rejected -> false
        | Accepted(result) -> (match Hol.conclusion result with
            | Equal(Abstract(Bool,Equal(Free(\"y\",Bool),Truth)),_) -> true
            | _ -> false))"
run_sealed_source "$hol
    let t = TypeVar(\"a\") in
    let x = Free(\"x\",t) in
    match Hol.assume (Equal(x,x)) with
    | Rejected -> false
    | Accepted(th) -> (match Hol.inst_type (ReplaceType(\"a\",TypeVar(\"b\"),ReplaceType(\"b\",Bool,NoTypes))) th with
        | Rejected -> false
        | Accepted(result) -> (match Hol.hypotheses result with
            | Hypothesis(Equal(Free(\"x\",TypeVar(\"b\")),Free(\"x\",TypeVar(\"b\"))),NoHypotheses) ->
                (match Hol.inst (ReplaceTerm(x,Bound(Zero),NoTerms)) th with
                 | Accepted(_) -> false
                 | Rejected -> (match Hol.inst (ReplaceTerm(x,Truth,NoTerms)) th with
                     | Accepted(_) -> false
                     | Rejected -> (match Hol.inst_type (ReplaceType(\"a\",Bool,ReplaceType(\"a\",t,NoTypes))) th with
                         | Rejected -> true
                         | Accepted(_) -> false)))
            | _ -> false))"
printf 'ok   hol-kernel-instantiation\n'

run_sealed_source "$hol
    let a = TypeVar(\"a\") in
    let id = Abstract(a,Bound(Zero)) in
    match Hol.define \"id\" id with
    | Rejected -> false
    | Accepted(th) -> (match Hol.hypotheses th with
        | NoHypotheses -> (match Hol.inst_type (ReplaceType(\"a\",Bool,NoTypes)) th with
            | Rejected -> false
            | Accepted(fact) -> (match Hol.conclusion fact with
                | Equal(Constant(\"id\",Arrow(Bool,Bool)),Abstract(Bool,Bound(Zero))) ->
                    (match Hol.type_of (Constant(\"id\",Arrow(Bool,TypeVar(\"b\")))) with
                     | Rejected -> (match Hol.define \"id\" Truth with Rejected -> true | _ -> false)
                     | _ -> false)
                | _ -> false))
        | _ -> false)"
run_sealed_source "$hol
    let a = TypeVar(\"a\") in
    let id = Abstract(a,Bound(Zero)) in
    match Hol.define \"bad\" (Equal(id,id)) with
    | Accepted(_) -> false
    | Rejected -> (match Hol.define \"bad\" (Free(\"x\",Bool)) with
        | Accepted(_) -> false
        | Rejected -> (match Hol.define \"bad\" (Constant(\"bad\",Bool)) with
            | Accepted(_) -> false
            | Rejected -> (match Hol.define \"bad\" Truth with
                | Accepted(_) -> true
                | Rejected -> false)))"
run_sealed_source "$hol
    let x = Free(\"x\",Bool) in
    match Hol.assume (Equal(x,Truth)) with
    | Rejected -> false
    | Accepted(first) -> (match Hol.assume (Equal(x,Equal(Truth,Truth))) with
        | Rejected -> false
        | Accepted(second) ->
            let definitions = DefineVariable(\"first\",x,DefineVariable(\"second\",x,NoDefinitions)) in
            match Hol.define_list definitions (Hol.deduct_antisym first second) with
            | Accepted(_) -> false
            | Rejected -> (match Hol.has_constant \"first\" with
                | true -> false
                | false -> (match Hol.has_constant \"second\" with
                    | true -> false
                    | false -> (match Hol.define_list (DefineVariable(\"first\",x,NoDefinitions)) first with
                        | Rejected -> false
                        | Accepted(th) -> Hol.matches (NoHypotheses) (Equal(Constant(\"first\",Bool),Truth)) th))))"
printf 'ok   hol-kernel-conservative-definitions\n'

article=$(cat "$root/src/hol_article.kml")
run_sealed_source "$hol $article
    let p = Free(\"p\",Bool) in
    let proof = Command(PushAssume(p),Command(SaveProof(\"p\"),Command(LoadProof(\"p\"),Command(DeductRule,NoCommands)))) in
    match Article.verify proof (NoHypotheses) (Equal(p,p)) with
    | VerifiedArticle -> (match Article.verify proof NoHypotheses Truth with
        | WrongSequent -> true
        | _ -> false)
    | _ -> false"
run_sealed_source "$hol $article
    let proof = Command(PushRefl(Truth),Command(LoadProof(\"missing\"),NoCommands)) in
    match Article.verify proof (NoHypotheses) (Equal(Truth,Truth)) with
    | BadInstruction(Succ(Zero)) -> (match Article.verify (Command(TransRule,NoCommands)) NoHypotheses Truth with
        | BadInstruction(Zero) -> (match Article.verify (Command(PushAssume(Truth),NoCommands)) NoHypotheses Truth with
            | WrongSequent -> (match Article.verify NoCommands NoHypotheses Truth with
                | BadFinalStack -> true
                | _ -> false)
            | _ -> false)
        | _ -> false)
    | _ -> false"
printf 'ok   hol-proof-article-replay\n'

run_sealed_source "$hol
    let pred = Abstract(Bool,Equal(Bound(Zero),Bound(Zero))) in
    let claim = Apply(pred,Truth) in
    match Hol.assume claim with
    | Rejected -> false
    | Accepted(assumption) -> (match Hol.define_type \"sub\" \"abs\" \"rep\" assumption with
        | Accepted(_) -> false
        | Rejected -> (match Hol.type_of (Free(\"x\",DefinedType(\"sub\"))) with
            | Accepted(_) -> false
            | Rejected -> (match Hol.beta claim with
                | Rejected -> false
                | Accepted(beta) -> (match Hol.sym beta with
                    | Rejected -> false
                    | Accepted(back) -> (match Hol.refl Truth with
                        | Rejected -> false
                        | Accepted(reflexive) -> (match Hol.eq_mp back reflexive with
                            | Rejected -> false
                            | Accepted(witness) -> (match Hol.define_type \"sub\" \"abs\" \"rep\" witness with
                                | Rejected -> false
                                | Accepted(TypeLaws(a,r)) ->
                                    (match Hol.hypotheses a with
                                     | NoHypotheses -> (match Hol.conclusion r with
                                        | Equal(Apply(_,Free(\"r\",Bool)),Equal(Apply(Constant(\"rep\",_),_),Free(\"r\",Bool))) ->
                                            (match Hol.type_of (Constant(\"abs\",Arrow(Bool,DefinedType(\"sub\")))) with
                                                | Accepted(_) -> (match Hol.define_type \"sub\" \"abs2\" \"rep2\" witness with
                                                    | Rejected -> true
                                                    | _ -> false)
                                                | _ -> false)
                                        | _ -> false)
                                     | _ -> false))))))))"
printf 'ok   hol-kernel-type-definitions\n'

run_sealed_source "$hol
    let a = TypeVar(\"a\") in
    let old = Arrow(a,a) in
    let v = Abstract(a,Bound(Zero)) in
    let pred = Abstract(old,Equal(Bound(Zero),Bound(Zero))) in
    match Hol.beta (Apply(pred,v)) with
    | Rejected -> false
    | Accepted(beta) -> (match Hol.sym beta with
        | Rejected -> false
        | Accepted(back) -> (match Hol.refl v with
            | Rejected -> false
            | Accepted(refl) -> (match Hol.eq_mp back refl with
                | Rejected -> false
                | Accepted(witness) -> (match Hol.define_type \"sub\" \"abs\" \"rep\" witness with
                    | Accepted(_) -> false
                    | Rejected -> (match Hol.define_type_poly \"sub\" (Parameter(\"a\",NoParameters)) \"abs\" \"rep\" witness with
                        | Rejected -> false
                        | Accepted(TypeLaws(law,_)) ->
                            (match Hol.inst_type (ReplaceType(\"a\",Bool,NoTypes)) law with
                             | Rejected -> false
                             | Accepted(fact) -> (match Hol.conclusion fact with
                                | Equal(_,Free(\"a\",TypeApplication(\"sub\",TypeArgument(Bool,NoTypeArguments)))) ->
                                    (match Hol.type_of (Free(\"x\",TypeApplication(\"sub\",NoTypeArguments))) with
                                        | Rejected -> true
                                        | Accepted(_) -> false)
                                | _ -> false)))))))"
printf 'ok   hol-kernel-parametric-type-definitions\n'
