# OpenCode and Stylix historical example

Use this only when a warning concerns a local setting that has already migrated,
but an upstream integration or theme generator may still inject it. Re-establish
provenance against the current pins before changing anything.

The verified original case was:

- The local OpenCode CLI configuration had already migrated.
- The pinned Stylix `modules/opencode/hm.nix` still injected `tui.theme = "stylix"`
  and generated `themes.stylix`.
- Home Manager's OpenCode module warned whenever `tui` was nonempty.
- `tui = lib.mkForce { };` was the minimal, targeted override only after checking
  the effective result: `tui` was `{ }`, `cli.theme.name` remained `stylix`,
  `themes.stylix` remained present, `OPENCODE_TUI_CONFIG` was absent, and the
  warning disappeared.

That case used scoped evaluation plus formatting and diff inspection; it did not
verify a build or activation. Do not generalize the empty forced attrset: first
trace module definitions, priority, generated artifacts, and the current warning
condition.

Official version-matched references, when relevant:

- <https://opencode.ai/v2/docs/cli/config>
- <https://opencode.ai/v2/docs/migrate-v1>
