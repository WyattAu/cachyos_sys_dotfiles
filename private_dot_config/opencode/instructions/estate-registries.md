# Estate registries (L0 pointers)

Canon: `~/dev/src/github.com/WyattAu/estate-registries` — policy EP-1..EP-8 in
`policy/EXTRACTION-POLICY.md`; full contracts in the `estate-registries` skill.
Published map: raw URL in the canon README (pin by commit for CI).

- **Lessons → records, never prose (EP-5):** new incidents go into

  `tools/mk_incidents.py` + `./build.sh` in the canon repo — never as
  narrative in AGENTS.md or instruction files.

- **Terms resolve via the ontology (EP-6):** `ontology/terms.json`

  (term → home → gloss). A term stated in two homes is a defect.

- **Estate facts via the meta-graph (EP-7):** `graph/estate.meta.graph.json`

  answers repo-kind / CI / estate-dependency questions; do not re-derive
  estate facts per session.

- **Extraction heuristics (EP-3):** ≥3 consumers → crate (dogfood the kit

  catalog first); concept in ≥2 canons → one address (SM-1); variation
  not understood → tolerate duplication.

- **The lint proposes; the operator extracts (EP-8):**

  `lint/candidates.json` is a triage queue, never auto-applied.

- Gates: `./build.sh --check` runs in the hourly sys-check; concept-lint

  runs weekly via `estate-concept-lint.timer`.

- Hosts without `~/dev/` carry only this pointer and the skill; the

  registries themselves are workstation-side.
