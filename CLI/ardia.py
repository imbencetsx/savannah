"""Adapted from ardia-browser/plugins cli-v0.6.0 (Apache-2.0, LICENSE-Ardia).
plugins/cli/ardia_cli/{call_cli,printable}.py. Savannah uses the strict JSON
parser, -p parameters and terminal-safe formatting without Ardia's transport.
"""
from __future__ import annotations

import json
import math
import re
import sys

MAX_STDIN_PARAMS = 1024 * 1024


class ParamsError(ValueError):
    pass


MAX_PARAMS_DEPTH = 64


def read_params_stdin(stdin=None) -> str:
    stream = stdin or sys.stdin
    binary = getattr(stream, "buffer", None)
    raw = binary.read(MAX_STDIN_PARAMS + 1) if binary is not None else stream.read(MAX_STDIN_PARAMS + 1).encode("utf-8", "surrogatepass")
    if len(raw) > MAX_STDIN_PARAMS:
        raise ParamsError("--params from stdin is over 1 MB")
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError as error:
        raise ParamsError(f"--params from stdin isn't UTF-8 (byte 0x{raw[error.start]:02x} at offset {error.start})") from None


def strict_json(text: str, what: str, depth: int = 0):
    def unique(pairs):
        found = {}
        for key, value in pairs:
            if key in found:
                raise ParamsError(f"{what} has the key {json.dumps(key)} twice")
            found[key] = value
        return found

    def no_constant(name):
        raise ParamsError(f"{what} has {name}, which isn't JSON")

    def finite_float(literal):
        value = float(literal)
        if not math.isfinite(value):
            raise ParamsError(f"{what} has the number {literal[:24]}, which is too large for JSON")
        return value

    def bounded_int(literal):
        value = int(literal)
        try:
            float(value)
        except OverflowError:
            raise ParamsError(f"{what} has the number {literal[:24]}…, which is too large for JSON") from None
        return value

    if not text.strip():
        raise ParamsError(f"{what} is empty; give a JSON object, like {{}}")
    try:
        value = json.loads(text, object_pairs_hook=unique, parse_constant=no_constant, parse_float=finite_float, parse_int=bounded_int)
    except RecursionError:
        raise ParamsError(f"{what} is nested deeper than {MAX_PARAMS_DEPTH} levels") from None
    except ValueError as error:
        raise ParamsError(f"{what} isn't valid JSON ({error})") from None
    checked(value, what, depth)
    return value


def checked(value, what: str, depth: int = 0) -> None:
    stack = [(value, depth)]
    while stack:
        item, depth = stack.pop()
        if isinstance(item, (dict, list)):
            if depth >= MAX_PARAMS_DEPTH:
                raise ParamsError(f"{what} is nested deeper than {MAX_PARAMS_DEPTH} levels")
            if isinstance(item, dict):
                for key in item:
                    plain_text(key, what)
                stack.extend((child, depth + 1) for child in item.values())
            else:
                stack.extend((child, depth + 1) for child in item)
        elif isinstance(item, str):
            plain_text(item, what)
        elif isinstance(item, float) and not math.isfinite(item):
            raise ParamsError(f"{what} has a number that is too large for JSON")


def plain_text(text: str, what: str) -> None:
    try:
        text.encode("utf-8")
    except UnicodeEncodeError as error:
        raise ParamsError(f"{what} has a lone surrogate (\\u{ord(text[error.start]):04x}), which isn't valid Unicode") from None


def build_params(raw: str | None, pairs: list[str], stdin=None) -> dict | None:
    params = None
    if raw is not None:
        if raw == "-":
            raw = read_params_stdin(stdin)
        params = strict_json(raw, "--params")
        if not isinstance(params, dict):
            raise ParamsError("--params must be a JSON object, like '{\"limit\": 10}'")
    for pair in pairs:
        key, sep, value = pair.partition("=")
        if not sep or not key or key == ":":
            raise ParamsError(f"-p {pair}: give key=value, or key:=json")
        params = params if params is not None else {}
        if key.endswith(":"):
            key = key[:-1]
            plain_text(key, f"-p {key}")
            params[key] = strict_json(value, f"-p {key}: the value after :=", depth=1)
        else:
            plain_text(key, f"-p {key}")
            plain_text(value, f"-p {key}")
            params[key] = value
    return params


FIELD_CONTROLS = re.compile(r"[\x00-\x1f\x7f-\x9f]")
TEXT_CONTROLS = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")
JSON_CONTROLS = re.compile(r"[\x7f-\x9f]")


def _escaped(found) -> str:
    return f"\\u{ord(found.group()):04x}"


def shown(value) -> str:
    text = "" if value is None else str(value)
    return FIELD_CONTROLS.sub(_escaped, text)


def inert(text: str) -> str:
    return TEXT_CONTROLS.sub(_escaped, text)


def json_safe(text: str) -> str:
    return JSON_CONTROLS.sub(_escaped, text)


def readable(value, indent: int = 0) -> list[str]:
    pad = "  " * indent
    if isinstance(value, dict):
        if not value:
            return [pad + "{}"]
        lines = []
        for key, item in value.items():
            if isinstance(item, (dict, list)) and item:
                lines.append(f"{pad}{shown(key)}:")
                lines.extend(readable(item, indent + 1))
            else:
                lines.append(f"{pad}{shown(key)}: {scalar(item)}")
        return lines
    if isinstance(value, list):
        if not value:
            return [pad + "[]"]
        lines = []
        for item in value:
            if isinstance(item, (dict, list)) and item:
                inner = readable(item, indent + 1)
                lines.append(f"{pad}- {inner[0].lstrip()}")
                lines.extend(inner[1:])
            else:
                lines.append(f"{pad}- {scalar(item)}")
        return lines
    return [pad + scalar(value)]


def scalar(value) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False)
    return shown(value)
