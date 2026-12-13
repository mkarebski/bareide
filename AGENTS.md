# BareIDE

A minimal terminal-first IDE built on WezTerm and Neovim,
designed for engineers familiar with traditional IDE workflows.

## Design principles

- Minimal by design.
- Familiar keyboard shortcuts.
- Terminal-first and AI-agent-friendly.
- Prefer native Neovim features over plugins.
- Every plugin must solve an actual problem.
- Vim expertise must not be a prerequisite.
- No preconfigured Neovim distributions.
- Keep the configuration modular and maintainable.
- Avoid speculative features and premature abstractions.

## Documentation

- Write README.md and all future README updates in English.

## Verification

- Run `./tests/run.sh` after each change. Extend the regression checks when adding a feature or fixing a bug they did not catch.

## Initial scope

- Consistent visual theme.
- Project explorer on the left.
- Editor with file tabs.
- Integrated terminal at the bottom.
- Minimal status bar.

## Golden rule

We're building an IDE, not a hobby around configuring an IDE.
