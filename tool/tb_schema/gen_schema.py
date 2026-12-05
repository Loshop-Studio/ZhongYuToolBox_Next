"""扫描 Flutter SDK，生成 Widget/构造参数 schema。

用法：
    python tool/tb_schema/gen_schema.py [flutter_root]
输出：
    docs/tb_widget_schema.json
    docs/tb_widget_coverage.md
"""

from __future__ import annotations

import json
import os
import re
import sys

DEFAULT_FLUTTER = r"C:\Users\losho\flutter"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def split_params(text: str) -> list[str]:
    parts, cur, depth = [], "", 0
    for ch in text:
        if ch in "([<":
            depth += 1
        elif ch in ")]>":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur.strip())
    return parts


def split_constructor(raw: str) -> tuple[list[str], list[str]]:
    depth, named_start = 0, -1
    for i, ch in enumerate(raw):
        if ch in "([<":
            depth += 1
        elif ch in ")]>":
            depth -= 1
        elif ch == "{" and depth == 0:
            named_start = i
            break
    if named_start < 0:
        return split_params(raw), []
    positional = raw[:named_start]
    named_raw = raw[named_start + 1 :]
    end = named_raw.rfind("}")
    if end >= 0:
        named_raw = named_raw[:end]
    return split_params(positional), split_params(named_raw)


ANNOTATION_RE = re.compile(r"^@[A-Za-z_]\w*(?:\([^)]*\))?\s*", re.S)


def parse_part(part: str, named: bool, field_types: dict[str, str]) -> dict | None:
    part = ANNOTATION_RE.sub("", part).strip()
    if not part or part.startswith("super."):
        return None
    required = part.startswith("required ")
    part = part.replace("required ", "", 1).strip()
    match = re.search(r"this\.([A-Za-z_][A-Za-z0-9_]*)", part)
    if match:
        name = match.group(1)
        return {
            "name": name,
            "named": named,
            "required": required,
            "type": field_types.get(name, "infer"),
        }
    match = re.match(
        r"(?P<type>[A-Za-z_][\w<>, ?.]*)\s+(?P<name>[A-Za-z_]\w*)\s*(?:=\s*(?P<default>.*))?$",
        part,
    )
    if match:
        return {
            "name": match.group("name"),
            "named": named,
            "required": required,
            "type": match.group("type").strip(),
            "default": (match.group("default") or "").strip() or None,
        }
    return None


def parse_params(raw: str, field_types: dict[str, str]) -> list[dict]:
    positional, named = split_constructor(raw)
    result = []
    for part in positional:
        parsed = parse_part(part, False, field_types)
        if parsed:
            result.append(parsed)
    for part in named:
        parsed = parse_part(part, True, field_types)
        if parsed:
            result.append(parsed)
    return result


CLASS_RE = re.compile(r"^class\s+([A-Za-z_]\w*)\s*(?:<[^>]*>)?\s+extends\s+([A-Za-z_]\w*)", re.M)


def scan_file(path: str) -> list[dict]:
    with open(path, encoding="utf-8", errors="ignore") as handle:
        source = handle.read()
    widgets = []
    for match in CLASS_RE.finditer(source):
        name, base = match.group(1), match.group(2)
        # 只保留 Widget 家族
        if "Widget" not in base and name not in ("Widget",):
            continue
        ctor_index = source.find(f"const {name}(", match.end())
        if ctor_index < 0:
            ctor_index = source.find(f"{name}(", match.end())
        if ctor_index < 0:
            continue
        start = source.find("(", ctor_index)
        depth = 0
        end = -1
        for i in range(start, len(source)):
            ch = source[i]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    end = i
                    break
        if end < 0:
            continue
        next_class = source.find("\nclass ", match.end())
        body = source[match.start() : next_class if next_class > 0 else len(source)]
        field_types = {
            m.group(2): m.group(1)
            for m in re.finditer(
                r"final\s+([A-Za-z_][\w<>, ?.]*?)\s+([A-Za-z_]\w*)\s*;", body
            )
        }
        params = parse_params(source[start + 1 : end], field_types)
        if not params:
            continue
        widgets.append(
            {
                "name": name,
                "extends": base,
                "file": os.path.basename(path),
                "params": params,
            }
        )
    return widgets


def main() -> None:
    flutter = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("FLUTTER_ROOT", DEFAULT_FLUTTER)
    roots = [
        os.path.join(flutter, "packages", "flutter", "lib", "src", name)
        for name in ("widgets", "material", "cupertino")
    ]
    widgets = []
    for root in roots:
        if not os.path.isdir(root):
            continue
        for current, _, files in os.walk(root):
            for name in files:
                if name.endswith(".dart"):
                    widgets.extend(scan_file(os.path.join(current, name)))

    # 去重（同名取参数最多的一份）
    dedup = {}
    for widget in widgets:
        existing = dedup.get(widget["name"])
        if existing is None or len(widget["params"]) > len(existing["params"]):
            dedup[widget["name"]] = widget
    widgets = sorted(dedup.values(), key=lambda item: item["name"])

    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    schema_path = os.path.join(ROOT, "docs", "tb_widget_schema.json")
    with open(schema_path, "w", encoding="utf-8") as handle:
        json.dump({"flutter": flutter, "widgets": widgets}, handle, ensure_ascii=False, indent=1)

    total_params = sum(len(widget["params"]) for widget in widgets)
    report = [
        "# Flutter Widget schema 覆盖率",
        "",
        f"- Flutter SDK: `{flutter}`",
        f"- Widget 类: **{len(widgets)}**",
        f"- 构造参数: **{total_params}**",
        "",
        "| Widget | 参数数 | 文件 |",
        "| --- | --- | --- |",
    ]
    for widget in widgets:
        report.append(
            f"| {widget['name']} | {len(widget['params'])} | {widget['file']} |"
        )
    with open(os.path.join(ROOT, "docs", "tb_widget_coverage.md"), "w", encoding="utf-8") as handle:
        handle.write("\n".join(report))
    print(f"widgets={len(widgets)} params={total_params} -> {schema_path}")


if __name__ == "__main__":
    main()




