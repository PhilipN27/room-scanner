# Agent and code-quality checks

Run these from the repository root. These are development-only tools; none is
embedded in the app, public contracts, Lambda bundles or portal assets.

## Agent guide validation

```sh
python3 -B Scripts/verify_agent_guides.py
python3 -B -m unittest Scripts/test_verify_agent_guides.py
```

The validator reads tracked `AGENTS.md` files and validates local links,
script/manifest references, npm commands against package inputs, and the root
command table against approved Python/Core/unsigned-Xcode forms. It rejects
untracked targets, repository escapes and symlinks. It does not run commands,
follow remote links, validate heading anchors or interpret arbitrary shell code.
New referenced files must be included in the intended Git change.

## Hosted lint

Use Node **24.15.0** and the isolated quality package's committed lockfile:

```sh
npm --prefix Tools/Quality ci --ignore-scripts
npm --prefix Tools/Quality test
npm --prefix Tools/Quality run lint
```

ESLint checks service, database, infrastructure and web TypeScript/JavaScript,
including tests and configuration scripts. Generated output is excluded.
Findings and warnings fail the command; there is no grandfathered baseline.
Negative controls prove unsafe `any`, suppressed type checking, unused locals,
undefined JavaScript names and unreachable code are caught.

TypeScript handles names and declaration merging, replacing the corresponding
JavaScript checks. The web's single `RoomScanWeb` namespace is intentionally
shared across its ordered script files; unused declarations inside it still
fail. The syntax-only parser uses reviewed TypeScript 5.9.3, independently of
the infrastructure compiler pin; each package's own typecheck remains required.

Three generic recommended checks do not fit the existing privacy contracts:
boundary validators deliberately reject control characters, secret references
are explicitly cleared after their last use, and public errors discard
provider-specific causes. These are documented configuration decisions, not
inline suppressions. The migration runner's guarded cleanup-error throw is
also covered by its dedicated advisory-lock tests rather than the generic
`no-unsafe-finally` rule. All other recommended checks remain active.

## Native lint

On macOS, install the exact official SwiftLint **0.65.1** artifact. The installer
checks both archive and executable SHA-256, rejects symlinks and refuses to
replace unknown existing files. It does not use Homebrew, require signing or
change Xcode:

```sh
python3 -B Scripts/install_swiftlint.py
python3 -B Scripts/verify_lint_controls.py
.artifacts/quality-tools/swiftlint-0.65.1/swiftlint lint --strict --no-cache --quiet --config .swiftlint.yml
```

The focused rule set checks all native sources/tests and the package manifest
for duplicate imports, identical operands, unused closure/binding/setter/control
flow constructs, fallthrough-only cases, and closure/signature consistency.
This is not a mass-formatting migration or a formatter. Safe, injected-fault and
restored-safe controls run against the real configuration.

CI runs a separate agent/hosted quality job and native lint before builds/tests.
Quality checks do not replace full native, hosted or release evidence.
