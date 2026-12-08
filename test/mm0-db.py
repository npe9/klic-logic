"""Check a complete MMB certificate and independently corrupted copies."""
import ast
import gzip
import re
import hashlib
from pathlib import Path
import struct
import subprocess
import sys
import tempfile


def certificate():
    header = struct.pack("<4sBBHIIIIIIQ", b"MM0B", 1, 1, 0, 1, 2, 48, 56, 96, 0, 0)
    sorts = bytes([4]) + bytes(7)
    tables = b"".join(struct.pack("<HBBI", 0, 0, 0, pointer) for pointer in (72, 80, 88))
    data = bytes(8) + (bytes([48, 0]) + bytes(6)) * 2
    proof = bytes([68, 2, 69, 2, 66, 4, 16, 0, 70, 5, 16, 20, 0, 0]) + bytes(4)
    return header + sorts + tables + data + proof


def definition_certificate(def_body=bytes([16, 0]), unfold=27, def_unify=48):
    header = struct.pack("<4sBBHIIIIIIQ", b"MM0B", 1, 1, 0, 2, 2, 48, 64, 120, 0, 0)
    sorts = bytes([4]) + bytes(7)
    tables = b"".join(struct.pack("<HBBI", 0, flags, 0, pointer)
                      for flags, pointer in [(0, 80), (128, 88), (0, 104), (0, 112)])
    data = (bytes(16) + bytes([def_unify, 0]) + bytes(6)
            + bytes([48, 0]) + bytes(6) + bytes([112, 1, 0]) + bytes(5))
    proof = bytes([68, 2, 69, 2, 77, 2 + len(def_body)]) + def_body
    proof += bytes([66, 4, 16, 0])
    body = bytes([80, 1, 17, 20, 23, 18, unfold, 24, 0])
    proof += bytes([70, 2 + len(body)]) + body
    return header + sorts + tables + data + proof + bytes(5)


def binder_certificate(mask=1):
    header = struct.pack("<4sBBHIIIIIIQ", b"MM0B", 1, 1, 0, 0, 2, 48, 48, 112, 0, 0)
    sorts = bytes([4]) + bytes(7)
    declarations = struct.pack("<HHIHHI", 2, 0, 64, 2, 0, 88)
    bound = struct.pack("<Q", (1 << 63) | 1)
    unify = bytes([114, 1, 0]) + bytes(5)
    data = bound + struct.pack("<Q", mask) + unify
    data += bound + struct.pack("<Q", 1) + unify
    proof = bytes([68, 2, 66, 5, 82, 1, 0, 70, 9, 18, 82, 1, 82, 1, 20, 0])
    return header + sorts + declarations + data + proof + bytes(5)


def run(data, *args):
    return subprocess.run([sys.argv[1], *args], input=data, capture_output=True, timeout=10)


def check_lean0():
    path = Path(__file__).with_name("mm0-upstream") / "lean0-selftest.mmb.gz"
    good = gzip.decompress(path.read_bytes())
    assert hashlib.sha256(good).hexdigest() == "56b8e3f19420ab955ad8fa4f31eb426c670208e5e7462b220e6754237ac0b6b5"
    result = run(good)
    assert result.returncode == 0 and result.stdout == b"verified_binary(21)\n", result

    check_lean0_names(good, path.with_name("lean0-selftest.mm0.gz"))

    bad = invalid_first_proof(good)
    result = run(bad)
    assert result.returncode and not result.stdout, result
    assert b"invalid_proof_command(32,0)" in result.stderr, result


def invalid_first_proof(certificate):
    # Locate the first theorem frame independently of the KL1 decoder.
    pos, = struct.unpack_from("<I", certificate, 24)
    while certificate[pos]:
        tag = certificate[pos] & 63
        operand_width = (0, 1, 2, 4)[certificate[pos] >> 6]
        end = pos + 1 + operand_width
        size = int.from_bytes(certificate[pos + 1:end], "little")
        assert size >= 1 + operand_width
        if tag in (6, 14):
            return certificate[:end] + bytes([32]) + certificate[end + 1:]
        pos += size
    raise AssertionError("Lean0 certificate has no theorem frame")


def check_lean_export():
    fixtures = Path(__file__).with_name("mm0-upstream")
    binary = gzip.decompress((fixtures / "lean0-eqsymm.mmb.gz").read_bytes())
    spec = gzip.decompress((fixtures / "lean0-eqsymm.mm0.gz").read_bytes())
    assert hashlib.sha256(binary).hexdigest() == "a615dcf396d2fb353591b4ef79657a42c8e4429f066f1bf611da4c5a3e07a559"
    assert hashlib.sha256(spec).hexdigest() == "76dd368b2b0bd37729514f87c539f447e27f3d862ff5806f87fff789aef8b03a"
    with tempfile.TemporaryDirectory() as scratch:
        filename = Path(scratch) / "eqsymm.mmb"
        filename.write_bytes(binary)
        result = run(spec, "pair", str(filename))
        assert result.returncode == 0 and result.stdout == b"verified_pair(56)\n", result

        opaque = b"def Eq_symm (u: lvl): expr;"
        assert spec.count(opaque) == 1
        for changed, error in (
            (b"term Eq_symm (u: lvl): expr;", b"public_header_mismatch"),
            (b"def Eq_symm (u: lvl): ctx;", b"formula_sort_mismatch"),
        ):
            result = run(spec.replace(opaque, changed), "pair", str(filename))
            assert result.returncode and not result.stdout and error in result.stderr, result

        filename.write_bytes(invalid_first_proof(binary))
        result = run(spec, "pair", str(filename))
        assert result.returncode and not result.stdout and b"invalid_proof_command(32,0)" in result.stderr, result


def check_lean0_names(certificate, spec_path):
    spec = gzip.decompress(spec_path.read_bytes())
    assert hashlib.sha256(spec).hexdigest() == "04a9e3652778fb48764b2c7a1d30eb3154afdc65716cfdfb305a346cf23ef6b0"
    result = run(spec, "source")
    assert result.returncode == 0, result.stderr
    source = ast.parse(result.stdout.decode().replace("binder_decl(def,", "binder_decl(definition,"), mode="eval").body
    assert source.func.id == "source_declarations"
    kinds = {"term": 5, "definition": 5, "axiom": 2, "theorem": 6}
    expected = []
    for declaration in source.args[0].elts:
        assert declaration.func.id == "located"
        body = declaration.args[1]
        if body.func.id == "sort":
            tag, name = 4, body.args[0]
        elif body.func.id == "binder_decl":
            tag, name = kinds[body.args[0].id], body.args[1]
        else:
            assert body.func.id == "notation"
            continue
        expected.append((tag, bytes(ast.literal_eval(name)).decode("ascii")))
    result = run(certificate, "names")
    assert result.returncode == 0, result.stderr
    parsed = ast.parse(result.stdout.decode(), mode="eval").body
    assert parsed.func.id == "public_names"
    actual = []
    for entry in parsed.args[0].elts:
        assert entry.func.id == "named"
        tag, name, _ = map(ast.literal_eval, entry.args)
        actual.append((tag, bytes(name).decode("ascii")))
    assert len(actual) == 559 and actual == expected
    check_lean0_headers(certificate, spec, parsed.args[0].elts)
    check_lean0_formulas(certificate, spec)
    check_paired_verification(certificate, spec)

    index, = struct.unpack_from("<Q", certificate, 32)
    table, = struct.unpack_from("<Q", certificate, index + 16)
    bad = bytearray(certificate)
    bad[table] ^= 1
    result = run(bad, "names")
    assert result.returncode and not result.stdout and b"invalid_public_name_record" in result.stderr


def check_lean0_headers(certificate, spec, indexed):
    result = run(spec, "headers")
    assert result.returncode == 0, result.stderr
    declarations = ast.parse(result.stdout.decode(), mode="eval").body.args[0].elts
    headers = [d.args[1] for d in declarations if d.args[1].func.id != "notation"]
    assert len(headers) == len(indexed)
    sorts = certificate[5]
    terms, theorems, term_at, theorem_at = struct.unpack_from("<IIII", certificate, 8)
    index_at, = struct.unpack_from("<Q", certificate, 32)
    name_at, = struct.unpack_from("<Q", certificate, index_at + 16)
    slot = {struct.unpack_from("<Q", certificate, name_at + 16 * i)[0]: i
            for i in range(sorts + terms + theorems)}
    for header, name in zip(headers, indexed):
        tag, name_bytes, offset = map(ast.literal_eval, name.args)
        assert ast.literal_eval(header.args[0]) == name_bytes
        i = slot[offset]
        if tag == 4:
            assert header.func.id == "sort_header"
            assert ast.literal_eval(header.args[1]) == certificate[40 + i]
            continue
        sig = header.args[1]
        if tag == 5:
            entry = term_at + 8 * (i - sorts)
            params, ret = sig.args[:2]
            assert sig.func.id in ("term", "definition")
        else:
            entry = theorem_at + 8 * (i - sorts - terms)
            assert sig.func.id == "rule" and sig.args[0].id == {2: "axiom", 6: "theorem"}[tag]
            params = sig.args[1]
        arity, flags, ptr = struct.unpack_from("<HHI", certificate, entry)
        assert arity == len(params.elts)
        actual = [struct.unpack_from("<Q", certificate, ptr + 8 * j)[0] for j in range(arity)]
        assert actual == [ast.literal_eval(arg.args[1]) << 56 for arg in params.elts]
        if tag == 5:
            assert flags == ast.literal_eval(ret) + (128 if sig.func.id == "definition" else 0)


def parse_ground(text):
    # Deep binary numerals can exceed the Python AST parser's nesting limit.
    tokens = iter(re.findall(r"[A-Za-z_][A-Za-z_0-9]*|[0-9]+|[(),\[\]]", text))
    token = next(tokens)

    def advance():
        nonlocal token
        token = next(tokens, None)

    def sequence(end):
        output = []
        if token != end:
            output.append(value())
            while token == ",":
                advance()
                output.append(value())
        assert token == end, (token, end)
        advance()
        return output

    def value():
        first = token
        advance()
        if first == "[":
            return sequence("]")
        if first.isdigit():
            return int(first)
        if token == "(":
            advance()
            return (first, *sequence(")"))
        return first

    result = value()
    assert token is None
    return result


def check_lean0_formulas(certificate, spec):
    result = run(spec, "elaborate")
    assert result.returncode == 0, result.stderr
    root, source = parse_ground(result.stdout.decode())
    assert root == "source_declarations"
    assert len(source) == 559
    sort_count = certificate[5]
    num_terms, _, terms_at, theorems_at = struct.unpack_from("<IIII", certificate, 8)
    index_at, = struct.unpack_from("<Q", certificate, 32)
    names_at, = struct.unpack_from("<Q", certificate, index_at + 16)
    name_entries = {}
    for i in range(len(source)):
        offset, pointer = struct.unpack_from("<QQ", certificate, names_at + 16 * i)
        name_entries[offset] = (i, certificate[pointer:certificate.index(0, pointer)])
    term_rows = [struct.unpack_from("<HHI", certificate, terms_at + 8 * i)
                 for i in range(num_terms)]
    term_names = {}
    for i, name in name_entries.values():
        if sort_count <= i < sort_count + num_terms:
            term_names[i - sort_count] = name

    def expression(offset, heap):
        encoded = certificate[offset]
        width = (0, 1, 2, 4)[encoded >> 6]
        end = offset + 1 + width
        operand = int.from_bytes(certificate[offset + 1:end], "little")
        tag = encoded & 63
        if tag == 50:
            return heap[operand], end
        assert tag in (48, 49)
        saved = len(heap)
        if tag == 49:
            heap.append(None)
        args = []
        for _ in range(term_rows[operand][0]):
            arg, end = expression(end, heap)
            args.append(arg)
        term = (term_names[operand], tuple(args))
        if tag == 49:
            heap[saved] = term
        return term, end

    def normalized(node):
        kind, *args = node
        if kind == "var":
            return ("var", args[0])
        assert kind == "term"
        return (bytes(args[0]), tuple(normalized(child) for child in args[1]))

    for decl, (i, _) in zip(source, (name_entries[pos] for pos in sorted(name_entries)), strict=True):
        kind, *fields = decl
        if kind == "definition":
            arity, _, ptr = term_rows[i - sort_count]
            expr, end = expression(ptr + 8 * (arity + 1), [("var", k) for k in range(arity)])
            assert certificate[end] == 0 and expr == normalized(fields[3]), i
        if kind == "rule":
            arity, _, ptr = struct.unpack_from("<HHI", certificate, theorems_at + 8 * (i - sort_count - num_terms))
            heap = [("var", k) for k in range(arity)]
            concl, end = expression(ptr + 8 * arity, heap)
            assert concl == normalized(fields[4]), i
            hyps = []
            while certificate[end] == 54:
                hyp, end = expression(end + 1, heap)
                hyps.append(hyp)
            assert certificate[end] == 0
            assert list(reversed(hyps)) == [normalized(h) for h in fields[3]], i


def check_paired_verification(certificate, spec):
    with tempfile.TemporaryDirectory() as scratch:
        filename = Path(scratch) / "selftest.mmb"
        filename.write_bytes(certificate)
        result = run(spec, "pair", str(filename))
        assert result.returncode == 0 and result.stdout == b"verified_pair(21)\n", result
        mutations = [
            (b"def n1: nat = $ s 0 $", b"def n1: nat = $ 0 $", b"definition_body_mismatch"),
            ("axiom le_s (i n: nat): $ i ≤ n $".encode(),
             "axiom le_s (i n: nat): $ n ≤ i $".encode(), b"hypotheses_mismatch"),
            (b"theorem lv1 (u v: lvl): $ leqv (limax (ls u) (ls v)) (ls (lmax u v)) $",
             b"theorem lv1 (u v: lvl): $ leqv (ls u) (ls u) $", b"conclusion_mismatch"),
        ]
        for old, new, error in mutations:
            assert spec.count(old) == 1
            result = run(spec.replace(old, new), "pair", str(filename))
            assert result.returncode and not result.stdout and error in result.stderr, result


def check_source_errors():
    for source, error in [
        (b"theorem t: $ a", b"unterminated_math"),
        (b"sort wff", b"missing_semicolon"),
        (b"strict term t: wff;", b"invalid_declaration_header"),
        (b"bogus t: wff;", b"unknown_declaration"),
    ]:
        result = run(source, "source")
        assert result.returncode and not result.stdout and error in result.stderr, result


def check_header_errors():
    for source, error in [
        (b"sort wff; term t: missing;", b"unknown_sort"),
        (b"sort wff; sort wff;", b"duplicate_sort"),
        (b"sort wff; axiom a (x x: wff): $ x $;", b"duplicate_binder"),
        (b"sort wff; theorem t: $ x $ >;", b"invalid_rule_signature"),
    ]:
        result = run(source, "headers")
        assert result.returncode and not result.stdout and error in result.stderr, result


def main():
    good = certificate()
    result = run(good)
    assert result.returncode == 0 and result.stdout == b"verified_binary(1)\n", result
    for offset, replacement, error in [
        (40, 0, b"nonprovable_conclusion"),
        (80, 54, b"unify_proof_mismatch"),
        (107, 16, b"invalid_final_stack"),
        (102, 20, b"unknown_theorem(0)"),
        (88, 0, b"unify_proof_mismatch"),
    ]:
        bad = good[:offset] + bytes([replacement]) + good[offset + 1:]
        result = run(bad)
        assert result.returncode and not result.stdout and error in result.stderr, (offset, result)
    result = run(definition_certificate())
    assert result.returncode == 0 and result.stdout == b"verified_binary(1)\n", result
    for bad, error in [
        (definition_certificate(bytes([80, 1, 0])), b"unknown_term(1)"),
        (definition_certificate(def_unify=50), b"unify_proof_mismatch"),
        (definition_certificate(unfold=31), b"invalid_proof_command"),
    ]:
        result = run(bad)
        assert result.returncode and not result.stdout and error in result.stderr, result
    result = run(binder_certificate())
    assert result.returncode == 0 and result.stdout == b"verified_binary(1)\n", result
    result = run(binder_certificate(mask=0))
    assert result.returncode and not result.stdout and b"disjoint_variable_violation" in result.stderr, result
    check_source_errors()
    check_header_errors()
    check_lean0()
    check_lean_export()
    print("ok   mm0-db, Lean0 self-test and Lean export")


if __name__ == "__main__":
    main()
