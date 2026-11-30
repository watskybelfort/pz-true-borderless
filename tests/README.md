# Tests

The repository has no test framework. These are plain scripts so they
stay runnable on any machine that has the interpreter and nothing else.

## In-game mod (Lua)

    lua tests/lua/run.lua

Requires Lua 5.1 or newer (last run with 5.4.7). No game install, no
Windows and no enforcer process are needed: engine globals are stubbed
in the test file. It covers settings parsing and clamping, monitor
selection, heartbeat freshness, the toggle key's saved state, and the
options panel's starting values.

Exit code is 0 when everything passes.

## Windows enforcer (PowerShell)

Not covered yet. The useful checks (the seamless checklist, publishing
monitors, moving a real window) need PowerShell on Windows and a live
`user32.dll`; they cannot run on the Linux machine this suite was
written on.
