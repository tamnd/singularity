"""Print the declarations of Mathlib that the nodes cite with mathlib: true, one in a line, sorted.

    python3 scripts/mathlib_names.py [MAP] > names.txt

scripts/MathlibRecord.lean reads the list and writes records/mathlib.json.
"""

import glob
import os
import sys

import yaml


def names(root):
    out = set()
    for p in glob.glob(os.path.join(root, "blueprint", "nodes", "*.yaml")):
        with open(p, encoding="utf-8") as f:
            lean = (yaml.safe_load(f) or {}).get("lean") or {}
        if lean.get("mathlib"):
            out.update(lean[k] for k in ("statement", "proof", "negation") if lean.get(k))
        for part in lean.get("parts") or []:
            if part.get("mathlib") and part.get("proof"):
                out.add(part["proof"])
    return sorted(out)


if __name__ == "__main__":
    print("\n".join(names(sys.argv[1] if len(sys.argv) > 1 else ".")))
