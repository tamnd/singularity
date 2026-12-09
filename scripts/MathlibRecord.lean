/-
Copyright (c) 2026 The singularity authors. All rights reserved.
Released under the Apache 2.0 licence as described in the file LICENSE.
-/
import Lean

/-!
# Write records/mathlib.json

The nodes of the map can cite a declaration of Mathlib with `mathlib: true`. This script writes the record of those
declarations, as the pinned Mathlib has them. Run it from a checkout of singularity-lean at the commit of
records/lean.json, after `lake exe cache get`, so that Mathlib is the pinned one:

```
python3 <map>/scripts/mathlib_names.py <map> > names.txt
lake env lean --run <map>/scripts/MathlibRecord.lean <mathlib version> <mathlib commit> <date> names.txt > <map>/records/mathlib.json
```

The version is the `mathlib` of records/lean.json. For each name the record has its kind, its file, its line, its
type and the axioms that it uses. A name that Mathlib does not have stops the script.
-/

open Lean Meta

def kindOf : ConstantInfo → Option String
  | .defnInfo _ => some "def"
  | .thmInfo _ => some "theorem"
  | .opaqueInfo _ => some "opaque"
  | .axiomInfo _ => some "axiom"
  | .inductInfo _ => some "inductive"
  | .ctorInfo _ => some "constructor"
  | _ => none

/-- The file of the module of `n` in the Mathlib repository, or "" for a module outside Mathlib. -/
def fileOf (env : Environment) (n : Name) : String :=
  match env.getModuleIdxFor? n with
  | some idx =>
    let m := env.header.moduleNames[idx.toNat]!
    if (`Mathlib).isPrefixOf m then (m.toString.replace "." "/") ++ ".lean" else ""
  | none => ""

def entry (env : Environment) (n : Name) (info : ConstantInfo) (kind : String) : CoreM Json := do
  let axioms ← collectAxioms n
  let line := match ← findDeclarationRanges? n with
    | some r => r.range.pos.line
    | none => 0
  let ty ← MetaM.run' (do return toString (← ppExpr info.type))
  return Json.mkObj [
    ("kind", kind),
    ("file", fileOf env n),
    ("line", line),
    ("axioms", toJson (axioms.map Name.toString |>.qsort (· < ·))),
    ("type", ty)]

unsafe def main (args : List String) : IO UInt32 := do
  let (version, commit, date, file) ← match args with
    | [v, c, d, f] => pure (v, c, d, f)
    | _ => do
      IO.eprintln "usage: lean --run MathlibRecord.lean <mathlib version> <mathlib commit> <date> <names file>"
      return 2
  let names := ((← IO.FS.readFile file).splitOn "\n").map (fun s => ((s.replace " " "").replace "\t" "").replace "\r" "") |>.filter (· ≠ "")
  enableInitializersExecution
  initSearchPath (← findSysroot)
  let env ← importModules #[{ module := `Mathlib }] {} (loadExts := true)
  let mut found := #[]
  for s in names do
    let n := s.toName
    match env.find? n with
    | none =>
      IO.eprintln s!"Mathlib has no declaration {s}"
      return 1
    | some info =>
      match kindOf info with
      | some k => found := found.push (n, info, k)
      | none =>
        IO.eprintln s!"{s} is not a definition, a theorem, an axiom or an inductive type"
        return 1
  let ctx : Core.Context := { fileName := "<mathlib record>", fileMap := default, maxHeartbeats := 0 }
  let (decls, _) ← (found.mapM fun (n, info, k) => do return (n.toString, ← entry env n info k)).toIO ctx { env }
  let out := Json.mkObj [
    ("repository", "https://github.com/leanprover-community/mathlib4"),
    ("mathlib", version),
    ("commit", commit),
    ("toolchain", Lean.versionString),
    ("built", date),
    ("decls", Json.mkObj (decls.toList.map fun (n, j) => (n, j)))]
  IO.println out.pretty
  return 0
