#!/usr/bin/env python3
import ast
import math
import operator
import sys

MAX_EXPR_LEN = 1000
MAX_EXPONENT = 10000

BIN_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
}

UNARY_OPS = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
}

CONSTANTS = {
    "pi": math.pi,
    "e": math.e,
    "tau": math.tau,
    "inf": math.inf,
    "phi": (1.0 + math.sqrt(5.0)) / 2.0,
}

FUNCTIONS = {
    "abs": abs,
    "round": round,
    "min": min,
    "max": max,
    "pow": pow,
    "sqrt": math.sqrt,
    "cbrt": getattr(math, "cbrt", lambda x: math.copysign(abs(x) ** (1.0 / 3.0), x)),
    "exp": math.exp,
    "log": math.log,
    "ln": math.log,
    "log10": math.log10,
    "log2": math.log2,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "asin": math.asin,
    "acos": math.acos,
    "atan": math.atan,
    "atan2": math.atan2,
    "sinh": math.sinh,
    "cosh": math.cosh,
    "tanh": math.tanh,
    "asinh": math.asinh,
    "acosh": math.acosh,
    "atanh": math.atanh,
    "floor": math.floor,
    "ceil": math.ceil,
    "trunc": math.trunc,
    "fabs": math.fabs,
    "fmod": math.fmod,
    "hypot": math.hypot,
    "degrees": math.degrees,
    "radians": math.radians,
    "deg": math.degrees,
    "rad": math.radians,
    "factorial": math.factorial,
    "gcd": math.gcd,
    "lcm": getattr(math, "lcm", None),
    "comb": math.comb,
    "perm": math.perm,
}
FUNCTIONS = {k: v for k, v in FUNCTIONS.items() if v is not None}


def eval_node(node: ast.AST):
    if isinstance(node, ast.Expression):
        return eval_node(node.body)

    if isinstance(node, ast.Constant):
        if isinstance(node.value, (int, float)) and not isinstance(node.value, bool):
            return node.value
        raise ValueError(f"Unsupported constant: {node.value!r}")

    if isinstance(node, ast.Name):
        key = node.id.lower()
        if key in CONSTANTS:
            return CONSTANTS[key]
        raise ValueError(f"Unknown identifier: {node.id}")

    if isinstance(node, ast.UnaryOp):
        op_type = type(node.op)
        if op_type not in UNARY_OPS:
            raise ValueError(f"Unsupported unary operator: {op_type.__name__}")
        return UNARY_OPS[op_type](eval_node(node.operand))

    if isinstance(node, ast.BinOp):
        op_type = type(node.op)
        if op_type not in BIN_OPS:
            raise ValueError(f"Unsupported operator: {op_type.__name__}")
        left = eval_node(node.left)
        right = eval_node(node.right)
        if op_type is ast.Pow and isinstance(right, (int, float)) and abs(right) > MAX_EXPONENT:
            raise ValueError("Exponent too large")
        return BIN_OPS[op_type](left, right)

    if isinstance(node, ast.Call):
        if not isinstance(node.func, ast.Name):
            raise ValueError("Only direct function calls are supported")
        if node.keywords:
            raise ValueError("Keyword arguments are not supported")
        fname = node.func.id.lower()
        if fname not in FUNCTIONS:
            raise ValueError(f"Unknown function: {node.func.id}")
        args = [eval_node(arg) for arg in node.args]
        if fname == "factorial" and len(args) == 1 and isinstance(args[0], int) and args[0] > 1000:
            raise ValueError("Factorial argument too large")
        return FUNCTIONS[fname](*args)

    raise ValueError(f"Unsupported expression: {type(node).__name__}")


def format_result(val) -> str:
    if isinstance(val, int) and not isinstance(val, bool):
        return str(val)
    if isinstance(val, float):
        if math.isnan(val) or math.isinf(val):
            return str(val)
        if abs(val) < 1e-15:
            return "0"
        if val.is_integer() and abs(val) < 1e15:
            return str(int(val))
        return f"{val:.12g}"
    return str(val)


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: calc.py <expression>", file=sys.stderr)
        return 1

    expr = " ".join(sys.argv[1:]).strip()
    if not expr:
        print("Empty expression.", file=sys.stderr)
        return 1
    if len(expr) > MAX_EXPR_LEN:
        print("Expression is too long.", file=sys.stderr)
        return 1

    normalized = (
        expr.replace("^", "**")
        .replace("×", "*")
        .replace("÷", "/")
        .replace("−", "-")
        .replace("π", "pi")
    )

    try:
        tree = ast.parse(normalized, mode="eval")
        result = eval_node(tree)
        print(format_result(result))
        return 0
    except ZeroDivisionError:
        print("Division by zero.", file=sys.stderr)
        return 1
    except SyntaxError as exc:
        print(f"Syntax error: {exc.msg}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"Calculation error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
