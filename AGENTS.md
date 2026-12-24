# AI Agent Repository Instructions

This is the one instruction file for every coding agent (Codex, Claude, Cursor, Copilot, Gemini). Keep personal tool files out of git; they are listed in `.gitignore`.


> **Current source of truth:** read `docs/AI_RULES.md`, `docs/PROJECT_CONTEXT.md`, `docs/ARCHITECTURE.md`, and `docs/DEFINITION_OF_DONE.md` before non-trivial work. The latest published release is listed on [GitHub Releases](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases); a version is released only once CI and its release assets are verified. Share/export/deletion implementation boundaries and known limitations are documented in `docs/PROJECT_CONTEXT.md` and `docs/ARCHITECTURE.md`. In particular, current app deletion removes app data and signs out but does not delete the Supabase Auth identity.

Welcome to the CineTrekker Android codebase.

This repository enforces an agent-independent, persistent engineering operating system.

## Canonical Instructions & Context
Before reading or modifying application code, you **MUST** read the following foundational documents in order:

1. **[AI_RULES.md](docs/AI_RULES.md)** — Core engineering rules, code standards, workflow protocol, and security invariants.
2. **[PROJECT_CONTEXT.md](docs/PROJECT_CONTEXT.md)** — Project overview, tech stack, routes, features, data models, and the Project Map.
3. **[ARCHITECTURE.md](docs/ARCHITECTURE.md)** — Layered architecture, data flows, offline sync, and technical invariants.
4. **[DEFINITION_OF_DONE.md](docs/DEFINITION_OF_DONE.md)** — Verification checklist, quality gates, and completion criteria.

## Engineering Workflow
Always adhere to the mandatory workflow:
```
UNDERSTAND ──> INVESTIGATE ──> PLAN ──> IMPLEMENT ──> TEST ──> VERIFY ──> DOCUMENT
```

## Quick Verification Commands
- Static Analysis: `flutter analyze`
- Test Suite: `flutter test`
- Run App: `flutter run --dart-define-from-file=.env`
- Build Release APK: `flutter build apk --release`
