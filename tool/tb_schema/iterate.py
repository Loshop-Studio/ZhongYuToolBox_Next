"""迭代生成工厂：analyze 报错的 Widget 加入 excluded.json，直到可编译。"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GEN = os.path.join(ROOT, "lib", "core", "plugins", "runtime", "tb_generated_factory.dart")
EXCLUDED = os.path.join(ROOT, "tool", "tb_schema", "excluded.json")
FACTORY = os.path.join(ROOT, "tool", "tb_schema", "gen_factory.py")
PY = sys.executable


def load() -> set[str]:
    if os.path.exists(EXCLUDED):
        with open(EXCLUDED, encoding="utf-8") as handle:
            return set(json.load(handle))
    return set()


def save(values: set[str]) -> None:
    with open(EXCLUDED, "w", encoding="utf-8") as handle:
        json.dump(sorted(values), handle, ensure_ascii=False, indent=1)


def case_at(lines: list[str], line_no: int) -> str | None:
    for index in range(min(line_no, len(lines)) - 1, -1, -1):
        match = re.search(r"case '([A-Za-z0-9_]+)':", lines[index])
        if match:
            return match.group(1)
    return None


def main() -> None:
    excluded = load()
    for iteration in range(20):
        subprocess.run([PY, FACTORY], check=True, stdout=subprocess.DEVNULL)
        result = subprocess.run(
            [r"C:\Users\losho\flutter\bin\cache\dart-sdk\bin\dart.exe", "analyze", GEN],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        output = result.stdout + result.stderr
        lines = open(GEN, encoding="utf-8").read().splitlines()
        names = set()
        non_case = []
        for match in re.finditer(
            r"error - .*?tb_generated_factory\.dart:(\d+):\d+ - ",
            output,
        ):
            line_no = int(match.group(1))
            name = case_at(lines, line_no)
            if name:
                names.add(name)
            else:
                non_case.append(line_no)
        if not names and not non_case:
            print(f"ok after {iteration} iterations, excluded={len(excluded)}")
            return
        if non_case and not names:
            print(f"stuck on helper errors: lines {non_case}")
            print(output[:4000])
            return
        excluded |= names
        save(excluded)
        print(f"iter {iteration}: drop {sorted(names)}")
    print("max iterations reached")


if __name__ == "__main__":
    main()


