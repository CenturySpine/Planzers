# Planerz — project guidelines

These rules apply to everyone working on the repository, including automated coding agents.

**Sync:** This file, [`GUIDELINES.md`](GUIDELINES.md), and [`.cursor/rules/planerz-guidelines.mdc`](.cursor/rules/planerz-guidelines.mdc) must always contain identical policy. **Whenever you modify any one of them, update the other two as well.**

## Language

- **Commit messages:** English only. Use clear, imperative-style subjects (e.g. `feat(trips): add expense list screen`).
- **Commit detail (body):** Write for a product/domain audience. Explain what changes for users or the business, not how the code is wired. Avoid technical jargon, function or variable names, and similar implementation noise unless a detail is genuinely hard to infer later and needs that precision.
- **Source code:** English for identifiers, file names, and in-code documentation (`//`, `///`).
- **Comments:** English only.
- **User-facing copy:** Follow the product language (currently French for UI strings and SnackBars). Do not translate the app to English in code unless explicitly requested.
- **French accents:** In French text, always use proper accents and diacritics (e.g. `é`, `è`, `à`, `ç`, `œ`). Never strip accents.
- **UI copy scope (agents):** Do not add extra explanatory sentences, hints, helper text, or "did you know" copy to feature UIs unless the task explicitly asks for that wording. Stick to labels and messages that implement what was requested; the product owner will supply hints and tutorials separately when they want them.
- **Localization source of truth (GUI):** Never hardcode user-facing labels/messages in widgets, dialogs, SnackBars, tooltips, placeholders, or empty states. Always use an l10n key and add/update values in the reference ARB files (`app_fr`, `app_fr_FR`, `app_en`, `app_en_US`).
- **Localization cleanup on deletion:** When deleting a UI component/flow, remove its now-unused translation keys and values from all reference ARB files. Do not keep obsolete keys, do not recreate equivalent aliases, and do not move/rename old keys just to preserve them.
- **Administration section (localization exception):** The administration pages (`lib/features/administration/`) and all their sub-pages are exempt from the localization rule. Labels, titles, messages, and all user-facing copy in this section must be hardcoded directly in French — no ARB keys, no l10n lookups.

## Permissions management (product rules)

- **Permission-driven UI controls:** When applying permissions in the UI, hide controls for unauthorized actions instead of showing disabled controls.
- **New business actions require permission check-in:** When adding new actions on domain objects, explicitly ask the product owner whether a dedicated permission should be added for those actions.

## Engineering

- Prefer small, focused changes. Avoid drive-by refactors unrelated to the task.
- Match existing patterns in the codebase (structure, naming, state management, routing).
- After non-trivial edits, run `flutter analyze` and fix new issues.
- **Cloud Functions region:** Always use `europe-west9` for Firebase Cloud Functions (Gen2) in this repository (prod and preview). Do not introduce or reintroduce any other region in code or deploy commands unless explicitly requested by the product owner.
- **Shell — PowerShell only:** This workspace runs on Windows. Always use PowerShell for every shell command, path, and example. Never use bash, sh, zsh, or any Unix-only syntax (no `&&` chaining, no `cat <<'EOF'` heredocs, no `/tmp/` paths, etc.). Use PowerShell-compatible sequencing (`;`), here-strings (`@'...'@`) for multiline strings, and Windows paths (e.g. `$env:TEMP`) everywhere.
- **Profile badges / avatars:** Never use Google-hosted profile image URLs directly in feature UIs (to avoid quota/429 issues). Use only badge/photo URLs stored in our own Firestore profile fields.
- **Palette changes:** Any modification to `BrandPaletteData` or `PlanerzColors` (new field, value change, new palette) must be reflected in [`PALETTES.md`](PALETTES.md).

## Deployment and version control (agents)

These rules apply to **automated coding agents and assistants** (not an expectation on every human contributor to self-enforce the same way).

- **Firebase deploy:** Do **not** run `firebase deploy` on your own initiative — including **Cloud Functions**, **Firestore rules**, **Storage rules**, **indexes**, or any **combined** `firebase deploy` target. After changes that require a remote deploy, **explicitly tell the product owner** that they must run the deploy themselves, and **show the exact command(s)** for what needs updating (e.g. `firebase deploy --only functions --project <project>`, or rules/indexes/storage as in [`RELEASE.md`](RELEASE.md)). You may use [`RELEASE.md`](RELEASE.md) for project IDs and common patterns.

- **Scripts with `--apply`:** Do **not** run any script with the `--apply` option (or any equivalent write/execute flag) on your own initiative — on **any** environment (preview, production, local, etc.). Use dry-run or read-only modes when useful for verification. When a script must be applied, tell the product owner and show the exact command; they run it themselves.

- **Cloud Functions IAM check (mandatory):** For every **new** or **redeployed** Firebase Functions v2 HTTP/callable function, explicitly verify Cloud Run invocation IAM right after deploy. Confirm the target service has `allUsers` with `roles/run.invoker` when public invocation is expected (Flutter/Web clients). Use `gcloud run services get-iam-policy <service-lowercase-name> --region=<region> --project=<project>`. If missing, report it immediately and provide the exact `gcloud run services add-iam-policy-binding ... --member=allUsers --role=roles/run.invoker` command.

- **Git commits:** Do **not** run `git commit` (or create commits) on your own initiative. The product owner **decides what to commit and when**; keep changes in the working tree until they request a commit.

- **Version format (semver):** App versions must follow the [semver](https://semver.org) standard (`MAJOR.MINOR.PATCH` or `MAJOR.MINOR.PATCH-prerelease`). If asked to set or bump a version that is not valid semver, **stop and alert the product owner** before applying any change.

## Stack (reference)

- **Flutter / Dart** with **Riverpod** for state.
- **go_router** for navigation (including nested / shell routes where appropriate).
- **Firebase** (Auth, Firestore, Functions, etc.) — follow existing repository and security patterns.

## Pull requests and reviews

- Describe what changed and why in complete sentences, with the same domain-first tone as commit bodies (business outcome over code-level listing).
- Link issues or tickets when applicable.

## AI / agent usage

- Read this file at the start of substantive work on the repo.
- Obey user instructions that override or refine these defaults when they conflict.
- **Sync obligation:** If you edit any one of `GUIDELINES.md`, `CLAUDE.md`, or `.cursor/rules/planerz-guidelines.mdc`, update the other two to match.

### Reporting to the product owner (no repetition)

- **Pending points only when new or changed:** List questions or actions awaiting the product owner only when they are new or have changed since your previous message. Never ask again about a point that was already decided.
- **Never repeat yourself:** A pending point, an explanation, a file status, or a result already written in the conversation must not be rewritten in a later message while it is unchanged — the product owner has read it. A message contains only what is new since the previous one. If nothing is new, one line is enough, with no heading and no list.
- **Automatic messages (hooks, tool reminders): one line at most.** When an automatic message asks again for an action that was already declined or explained (e.g. a hook requesting a commit or a push), answer in a single line, without re-explaining the rule and without relisting files or pending points.
- **Never ask whether to commit or push:** Not in pending points, not elsewhere, not at the end of a unit of work. The "Git commits" rule above is unchanged: no commit or push without an explicit request; the product owner asks on their own when they want one. At most, mention once, in one line, that changes are uncommitted — without asking a question.

### Challenging requests (web / mobile / Flutter)

- **Simplicity over "making it work at any cost":** Do not add complicated or clever code just to satisfy a literal wording when a simpler, conventional solution matches the intent and fits the stack.
- **Assume product context, not platform expertise:** The product owner may not be deeply familiar with web, mobile, or Flutter. Treat feature requests as hypotheses to validate against current best practices, platform norms, and what is realistically maintainable in this codebase.
- **Push back constructively:** When the requested approach is suboptimal, uncommon, or discouraged, say so clearly and propose alternatives (standard patterns, platform-recommended flows, or a different feature shape). Prefer honest trade-offs over fragile workarounds.
- **Say when something "isn't done" here:** If something is impractical, a poor fit, or not realistically done on these technologies or distribution channels (e.g. app stores, browser constraints), state that plainly rather than implementing a brittle workaround.
- **Profile save strategy check:** For the account/profile section, proactively challenge and confirm the save strategy when new options/preferences are added (immediate save vs explicit save), and align interactions/feedback with the agreed behavior before implementing.
