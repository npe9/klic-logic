"""Check ordered contents, cached heights, and balance after every mutation."""
import ast
import random
import subprocess
import sys


def call_args(node, name, arity):
    assert isinstance(node, ast.Call) and isinstance(node.func, ast.Name), ast.dump(node)
    assert node.func.id == name and len(node.args) == arity, ast.dump(node)
    return node.args


def tree(node, low=None, high=None):
    if isinstance(node, ast.Name):
        assert node.id == "empty", ast.dump(node)
        return 0, {}
    key, value, height, left, right = call_args(node, "node", 5)
    key = bytes(ast.literal_eval(key))
    assert low is None or low < key, (low, key)
    assert high is None or key < high, (key, high)
    left_height, smaller = tree(left, low, key)
    right_height, larger = tree(right, key, high)
    height = ast.literal_eval(height)
    assert height == 1 + max(left_height, right_height), (key, height)
    assert abs(left_height - right_height) <= 1, (key, left_height, right_height)
    return height, {**smaller, key: ast.literal_eval(value), **larger}


def fixtures():
    values = [bytes([x]) for x in range(64)]
    yield from (("put", key, i) for i, key in enumerate(values))
    yield from (("remove", key, None) for key in values[::2])
    yield from (("remove", key, None) for key in reversed(values))
    rng = random.Random(78)
    keys = [b"", b"x", b"x\x00", b"x\xff"] + values + [b"x" + key for key in values]
    for i in range(500):
        key = rng.choice(keys)
        yield ("put", key, i) if rng.randrange(3) else ("remove", key, None)


def main():
    commands = list(fixtures())
    terms = [f"put({list(key)},{value})" if op == "put" else f"remove({list(key)})"
             for op, key, value in commands]
    program = "[" + ",".join(terms) + "].\n"
    lines = subprocess.run([sys.argv[1]], input=program, text=True, check=True,
                           capture_output=True, timeout=30).stdout.splitlines()
    assert len(lines) == len(commands), len(lines)
    expected = {}
    for (op, key, value), line in zip(commands, lines):
        if op == "put":
            expected[key] = value
        else:
            expected.pop(key, None)
        node, = call_args(ast.parse(line, mode="eval").body, "ok", 1)
        root, = call_args(node, "table", 1)
        _, actual = tree(root)
        assert actual == expected, (op, key, actual, expected)
    print(f"ok   kml-table ({len(commands)} mutations)")


if __name__ == "__main__":
    main()
