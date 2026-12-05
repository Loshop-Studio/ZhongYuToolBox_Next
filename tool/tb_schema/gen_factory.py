"""从 tb_widget_schema.json 生成 Dart 工厂。

用法：
    python tool/tb_schema/gen_factory.py [--exclude FILE]
输出：
    lib/core/plugins/runtime/tb_generated_factory.dart

策略：
- 必填参数类型不认识 → 跳过该 Widget；
- 可选参数类型不认识/默认值不安全 → 省略该参数（构造函数自己用默认值）；
- 可空参数 → 传转换后的值（null 合法）；
- 非空可选参数有安全默认值 → 属性缺失时用默认值；
- 生成后用 analyze 迭代，把编译失败的 Widget 写进 excluded.json。
"""

from __future__ import annotations

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCHEMA = os.path.join(ROOT, "docs", "tb_widget_schema.json")
OUT = os.path.join(ROOT, "lib", "core", "plugins", "runtime", "tb_generated_factory.dart")
BLACKLIST = os.path.join(ROOT, "tool", "tb_schema", "excluded.json")

ENUMS = {
    "TextAlign": "TextAlign.values",
    "TextDirection": "TextDirection.values",
    "TextOverflow": "TextOverflow.values",
    "MainAxisAlignment": "MainAxisAlignment.values",
    "CrossAxisAlignment": "CrossAxisAlignment.values",
    "MainAxisSize": "MainAxisSize.values",
    "Axis": "Axis.values",
    "BoxFit": "BoxFit.values",
    "WrapAlignment": "WrapAlignment.values",
    "VerticalDirection": "VerticalDirection.values",
    "StackFit": "StackFit.values",
    "Clip": "Clip.values",
}

SAFE_DEFAULT = re.compile(
    r"^(null|true|false|-?\d+(\.\d+)?|EdgeInsets\.[A-Za-z]+|Alignment\.[A-Za-z]+|"
    r"(TextAlign|TextDirection|TextOverflow|MainAxisAlignment|CrossAxisAlignment|"
    r"MainAxisSize|Axis|BoxFit|WrapAlignment|VerticalDirection|StackFit|Clip)\.[A-Za-z]+)$"
)


def converter(type_name: str) -> str | None:
    t = type_name.replace(" ", "")
    nullable = t.endswith("?")
    base = t[:-1] if nullable else t
    if base == "String":
        return "(_str(%s) ?? '')"
    if base == "int":
        return "_int(%s)"
    if base == "double":
        return "_double(%s)"
    if base == "num":
        return "_num(%s)"
    if base == "bool":
        return "_bool(%s)"
    if base == "Color":
        return "_color(%s, theme)"
    if base in ("EdgeInsets", "EdgeInsetsGeometry"):
        return "_insets(%s)"
    if base in ("Alignment", "AlignmentGeometry"):
        return "_alignment(%s)"
    if base == "TextStyle":
        return "_textStyle(%s, theme)"
    if base == "FontWeight":
        return "_fontWeight(%s)"
    if base == "BorderRadius":
        return "_radius(%s)"
    if base == "Duration":
        return "_duration(%s)"
    if base == "Curve":
        return "_curve(%s)"
    if base == "BoxConstraints":
        return "_constraints(%s)"
    if base in ENUMS:
        return f"_enum({ENUMS[base]}, %s)"
    if base == "Widget":
        return "_child(%s, children)"
    if base == "List<Widget>":
        return "_children(%s, children)"
    return None


def generate() -> tuple[str, int]:
    with open(SCHEMA, encoding="utf-8") as handle:
        schema = json.load(handle)
    excluded = set()
    if os.path.exists(BLACKLIST):
        with open(BLACKLIST, encoding="utf-8") as handle:
            excluded = set(json.load(handle))

    cases = []
    for widget in schema["widgets"]:
        name = widget["name"]
        if name in excluded or not name or not name[0].isupper():
            continue
        params = widget["params"]
        if not params:
            cases.append("    case '%s':\n      return %s();" % (name, name))
            continue
        valid = True
        args = []
        for param in params:
            pname = param["name"]
            if pname == "key":
                args.append("key: _key(props['key'])")
                continue
            raw_type = (param.get("type") or "").replace(" ", "")
            named = param.get("named", False)
            required = param.get("required", False)
            default = (param.get("default") or "").strip()
            nullable = raw_type.endswith("?")

            is_callback = (
                raw_type.startswith("VoidCallback")
                or raw_type.startswith("voidFunction(")
                or raw_type.startswith("ValueChanged<")
            )
            if is_callback:
                if required:
                    callback = "(_) {}" if "ValueChanged" in raw_type else "() {}"
                    args.append(f"{pname}: {callback}" if named else callback)
                continue

            if raw_type in ("IconData", "IconData?"):
                expr = f"_iconData(props['{pname}'])"
                args.append(f"{pname}: {expr}" if named else expr)
                continue

            conv = converter(param.get("type", ""))
            if conv is None:
                if required:
                    placeholder = (
                        f"throw UnimplementedError('tb: unsupported {name}.{pname}')"
                    )
                    args.append(f"{pname}: ({placeholder})" if named else f"({placeholder})")
                    continue
                # 可选但类型不认识：省略，使用构造函数默认值。
                continue
            expr = conv % f"props['{pname}']"

            if named:
                if required:
                    args.append(f"{pname}: {expr}" + ("" if nullable else "!"))
                elif nullable:
                    args.append(f"{pname}: {expr}")
                elif default and SAFE_DEFAULT.match(default):
                    args.append(
                        f"{pname}: props['{pname}'] == null ? {default} : {expr}!"
                    )
                else:
                    # 非空可选但默认值不可安全内联：省略该参数。
                    continue
            else:
                if required:
                    args.append(expr + ("" if nullable else "!"))
                elif nullable:
                    args.append(expr)
                elif default and SAFE_DEFAULT.match(default):
                    args.append(
                        f"props['{pname}'] == null ? {default} : {expr}!"
                    )
                else:
                    # 可选位置参数：省略它（以及后面的位置参数），使用默认值。
                    continue
        if not valid:
            continue
        cases.append(
            "    case '%s':\n      return %s(\n        %s,\n      );"
            % (name, name, ",\n        ".join(args))
        )

    body = open(os.path.join(ROOT, "tool", "tb_schema", "factory_body.tmpl"), encoding="utf-8").read()
    body = body.replace("__CASES__", "\n".join(cases))
    return body, len(cases)


def main() -> None:
    body, count = generate()
    with open(OUT, "w", encoding="utf-8") as handle:
        handle.write(body)
    print(f"generated {count} widgets -> {OUT}")


if __name__ == "__main__":
    main()






