# AutomatedLabExtension — Development Process Guide

Process revision 1.0 — 2026-12-01

## Repository and source of truth

- GitHub: https://github.com/mfgjwaterman/AutomatedLabExtension
- Local repository: `E:\Github\AutomatedLabExtension`
- Current checkpoint: `DEVELOPMENT-STATUS.md`

GitHub is authoritative for committed source; the local working tree is authoritative for uncommitted changes. Inspect the complete relevant files from the correct branch before proposing changes. If access fails, request the actual files or command output. Never reconstruct existing code from AI memory. Record the baseline commit and branch.

## Collaboration rules

Discuss decisions in Dutch; write code, comments, help and repository documentation in English. Agree scope and acceptance criteria before implementation. Work in meaningful, independently verifiable steps, avoiding unnecessary microsteps and repeated discovery. Develop production functionality incrementally where useful; deliver complete reusable test scripts after agreeing their design. Provide complete replacement files with canonical destinations and distinct revision filenames during iteration. Provide exact execution commands and expected results. The maintainer runs local lab and Git commands. Distinguish proposed, inspected, executed, user-confirmed and independently verified work. Never claim unperformed validation. Investigate test fixtures, assertions, environment and product behavior separately; never weaken assertions merely to pass. Preserve validated contracts and obtain agreement before changing shared helpers. Batch README, CHANGELOG, manifest and other release-related root updates at the end; the status checkpoint is the exception. Explicitly record blockers, assumptions and deviations.

## Development lifecycle

| Phase | Deliverable | Exit gate |
|---|---|---|
| 1. Initialization | Verify repository, baseline, branch, lab; create development branch | Clean baseline and scope confirmed |
| 2. Requirements | Purpose, supported scenarios, exclusions, dependencies, acceptance criteria | Approved scope |
| 3. Technical design | Parameters, architecture, security, behavior, output contract | Approved design |
| 4. Test design | Numbered lifecycle and negative test register, fixtures and cleanup | Approved expected outcomes |
| 5. Implementation | Public function and justified private helpers | Agreed functionality implemented |
| 6. Functional acceptance | Actual public interface, independent checks, failure/recovery, repeat execution | Evidence supports contract |
| 7. Regression implementation | Complete reusable lifecycle and error-handling scripts | New tests pass; cleanup verified |
| 8. Full regression | Run existing and new scripts individually | All applicable tests executed and passed |
| 9. Static analysis | Resolve findings, document targeted suppressions, rerun affected tests | Zero diagnostics in agreed scope |
| 10. Documentation/versioning | Batch root updates, manifest, exports, help and limitations | Module validation and diff checks pass |
| 11. Release | Commit, push, PR, merge, tag and publish | Release points to intended commit |
| 12. Closure | Verify repository, release and module; update checkpoint | Evidence or explicit maintainer confirmation |

For documentation-only or test-only changes, mark irrelevant phases not applicable with a reason. Record completion and the next action at meaningful milestones.

### Initialization

Run from the repository root:

```powershell
Set-Location E:\Github\AutomatedLabExtension
git status --short
git branch --show-current
git fetch origin --prune
git log -1 --oneline
git tag --list
```

After confirming a clean tree and agreeing the release version:

```powershell
git switch main
git pull --ff-only origin main
git switch -c develop/vX.Y.Z
```

Replace placeholders with approved values. Never discard local work, force-push or overwrite existing tags.

### Requirements, design and test register

Record objective, scope, non-goals, prerequisites, function name, parameter types/defaults/validation, privileges, security boundaries, dependencies and side effects. Specify behavior for absent, matching and conflicting resources; local versus remote errors, per-machine isolation where applicable, partial configuration and recovery. Define exact output properties, types, action values and validation semantics. For each test record ID, description, precondition, action, independent observation, expected outcome and cleanup. Document exclusions and unresolved decisions.

### Implementation and acceptance

Inspect the loader, manifest, relevant public functions and private execution helpers. Preserve existing architecture unless a change is approved. Validate through the public module interface; if temporary dot-sourcing is necessary before export updates, repeat public acceptance afterward. Independently inspect actual resulting state using native commands or clients. A successful result object alone is insufficient. Verify repeated execution, matching-resource preservation, conflict rejection and recovery. Do not assume transactional rollback.

## File conventions

| Location | Deliverable |
|---|---|
| `Public/<Area>/<Verb>-ALE<Noun>.ps1` | Public function; approved verb and singular noun |
| `Private/` | Shared helpers only when justified |
| `Tests/Test-ALE<Feature>Lifecycle.ps1` | Positive and lifecycle regression |
| `Tests/Test-ALE<Feature>ErrorHandling.ps1` | Negative and recovery regression |
| `Tests/Test-ALEModule.ps1` | Review existing discovery; modify only when needed |
| `Examples/` | Optional, explicitly agreed example |
| `README.md` | Requirements, syntax, behavior, tests, limitations |
| `CHANGELOG.md` | Release history and evidence-backed validation |
| `AutomatedLabExtension.psd1` | Version, exports and relevant metadata |
| `AutomatedLabExtension.psm1` | Loader changes only if required |
| `DEVELOPMENT-STATUS.md` | Current checkpoint and handover |

Do not introduce a new runner, dependency, example or helper without agreement. Preserve existing encoding and line-ending conventions where possible.

## PowerShell engineering standards

Deployment host minimum: PowerShell 7.3. Remote Windows PowerShell 5.1 compatibility has previously been validated; check remote syntax accordingly. Use comment-based help, CmdletBinding, typed parameters and meaningful validation. Inspect `Invoke-ALELabCommand` before relying on or changing its behavior. Preserve per-machine error isolation and successful pipeline output where applicable. Dependency failures may appear on different streams; verify actual behavior. Return structured objects according to the agreed contract; keep diagnostics out of the success stream. Avoid hardcoded lab-specific production values. Preserve matching resources and reject incompatible configuration rather than silently overwriting it.

## Regression test standard

Use standalone PowerShell tests without an external test framework. Inspect current DNS and PKI scripts as reference implementations. Include `#Requires -Version 7.3`, help, CmdletBinding, explicit parameters, explicit permission for state changes, module imports, active lab validation, unique fixtures and prerequisite checks. Use stable test IDs, independent observations, strict success assertions, Stopwatch durations and structured results following existing conventions (Id, Description, Status, DurationMs, Message). Use try/finally cleanup, ownership checks and independent removal verification. Fail the overall script when required cases or cleanup fail.

Never infer success from truthy strings or multiple pipeline objects. Distinguish expected negative-test errors from unexpected failures. Use dedicated lab machines. Never remove unrelated resources or uninstall shared roles merely to clean fixtures. Document residual logs and cache effects. For network failure tests verify application-layer failure independently: DNS failure alone does not establish HTTP failure. Distinguish initial failure with a fresh name from failure after previous successful access.

Run all applicable scripts individually using the validated commands in the status document. Record expected, executed, passed, failed and skipped counts, cleanup, environment and source revision. A skipped case is not a pass. On failure preserve output, classify the cause, inspect source, correct and rerun. Production/shared-helper changes require full regression; test-only changes require affected tests to be rerun, with scope documented.

## Static analysis and quality gates

Use PSScriptAnalyzer with established configuration. Record version and scope. Module validation covers runtime; analyze new or changed tests/examples separately.

```powershell
.\Tests\Test-ALEModule.ps1
Invoke-ScriptAnalyzer -Path .\Tests\<NewTestScript>.ps1
```

Require zero diagnostics in agreed scope. Use only narrowly targeted, justified suppressions; remote variable transfer and mandatory guarded cleanup may justify these after inspection. Track historical findings separately; never claim repository-wide cleanliness from scoped results.

Release gates: agreed functionality, independent verification, idempotency, conflict preservation, error handling, output contract, all applicable regression cases passed, cleanup verified, static analysis clean in scope, manifest and exports validated, documentation consistent and release verified. Exceptions require explicit approval and documentation.

## Documentation and versioning

Follow Semantic Versioning and Keep a Changelog. Agree version before branching. Backward-compatible features normally increment minor; compatible fixes or test-only patches may increment patch; breaking changes require explicit review. Documentation-only process changes need no software release. Obtain current root files and update together. Preserve history and distinguish current from historical evidence, including whether regression ran before a manifest-only version increment.

```powershell
Test-ModuleManifest -Path .\AutomatedLabExtension.psd1
Import-Module .\AutomatedLabExtension.psd1 -Force
Get-Module AutomatedLabExtension | Select-Object Name, Version
Get-Command -Module AutomatedLabExtension
.\Tests\Test-ALEModule.ps1
git status --short
git diff --stat
git diff --check
```

Review actual diffs, not just sizes. Untracked files are excluded from ordinary git diff; inspect and check staged changes.

## Release management

Use Git and GitHub CLI. Replace placeholders, check command success before continuing and stage only approved files.

```powershell
git add -- <approved-files>
git diff --cached --stat
git diff --cached --check
git diff --cached
git commit -m "<approved message>"
git push -u origin develop/vX.Y.Z
gh pr create --base main --head develop/vX.Y.Z --title "<title>" --body "<reviewed summary>"
gh pr view <PR> --json state,mergeable,mergeStateStatus,reviewDecision,statusCheckRollup
```

Review PR diff and checks; never bypass required reviews. Then:

```powershell
gh pr merge <PR> --merge --delete-branch
git switch main
git pull --ff-only origin main
git status --short
git rev-parse HEAD
gh pr view <PR> --json state,mergedAt,mergeCommit
```

Confirm intended merge commit, clean tree and absent release tag before tagging. For software releases only:

```powershell
git tag -a vX.Y.Z -m "AutomatedLabExtension vX.Y.Z"
git push origin vX.Y.Z
gh release create vX.Y.Z --verify-tag --title "AutomatedLabExtension vX.Y.Z" --notes "<reviewed release notes>"
```

Release notes include scope, changes, evidence and limitations. Use `--latest` only when intended. Documentation-only changes omit tagging and release creation.

### Final verification

```powershell
git branch --show-current
git status --short
git log -1 --oneline
git branch -a
git rev-parse 'vX.Y.Z^{commit}'
git ls-remote --tags origin vX.Y.Z 'vX.Y.Z^{}'
gh release view vX.Y.Z --json tagName,name,isDraft,isPrerelease,publishedAt,url
Import-Module .\AutomatedLabExtension.psd1 -Force
Get-Module AutomatedLabExtension | Select-Object Name, Version
```

Confirm local and remote peeled tag commits, published release state, version, branch cleanup and clean tree. Distinguish annotated tag object ID from target commit. Record actual output or explicitly label maintainer confirmation without retained output.

## Checkpoints and chat handover

Update DEVELOPMENT-STATUS.md after meaningful milestones and before changing chats. Record phase, last completed step, next exact action, approved decisions, changed files, branch/commit, local-only work, test evidence, blockers and deferred debt. Link larger evidence rather than copying all logs. Preserve local changes and provide the latest status file directly if uncommitted. Do not commit unfinished production work solely for assistant visibility. Never publish credentials or confidential customer/lab information.

### New chat starter

> Continue AutomatedLabExtension development using https://github.com/mfgjwaterman/AutomatedLabExtension. Read DEVELOPMENT.md and the latest DEVELOPMENT-STATUS.md. Confirm the branch, baseline and next agreed action. Inspect relevant current source files before proposing changes. Ask for local-only files or missing evidence when necessary. Follow the agreed workflow and do not repeat completed steps without a documented reason.

Summarize the checkpoint, identify discrepancies and proceed with the next meaningful step. A new chat is not a new project initialization unless the recorded phase requires it.
