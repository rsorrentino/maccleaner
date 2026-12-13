# Contributing

Issues and pull requests are welcome.

## Develop

```sh
swift test
```

- `Sources/CleanerCore`: all cleaning logic, no UI.
- `Sources/MacCleaner`: the menu bar app.

## Rules for changes

- Write a failing test first.
- Tests use a temporary fake home. Never touch the real one or run a real cleaning tool.
- Files are deleted only after passing `SafetyGuard`.
- Anything that cannot be recreated must require the user's approval.
- No third-party dependencies.

## Adding a cleaning rule

Add it to `Sources/CleanerCore/Rules.swift`, say in the pull request why the files come back by themselves, and extend `builtInRulesDeleteOnlyWhatTheyShould`.

Contributions are licensed under the [MIT License](LICENSE).
