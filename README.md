# runtime-async-hot-reload-repro

With `runtime-async=on`, a Hot Reload edit does not reach an async method that is already suspended at an `await`: it resumes in the old code. With classic async it resumes in the new code. `dotnet watch` reports "changes applied" in both cases.

Tracking issue: [dotnet/roslyn#77954](https://github.com/dotnet/roslyn/issues/77954) (EnC support for runtime async).

CI: [run 47427033994](https://github.com/TheCodeTraveler/runtime-async-hot-reload-repro/actions/runs/47427033994)
Upstream comment: [dotnet/roslyn#77954](https://github.com/dotnet/roslyn/issues/77954#issuecomment-7424843379)

## Repro

```sh
./run.sh runtime-async ORIGINAL Async   # bug: the suspended call keeps ORIGINAL; a new call gets EDITED
./run.sh classic EDITED IL              # control: the suspended call picks up EDITED
```

No debugger is attached (`dotnet watch`, Debug). Versions are listed at the end.

`run.sh` copies the project to `results/<project>`, starts `dotnet watch run --non-interactive` (polling file watcher), edits `ORIGINAL` to `EDITED` in the loop body after tick 2, and asserts what the ticks after Hot Reload's "changes applied" print.

## Observed vs expected

The loop (shape of `BackgroundService.ExecuteAsync`):

```csharp
for (var tick = 0; tick < ticks; tick++)
{
	await Task.Delay(1000);
	Console.WriteLine($"{call} tick {tick}: ORIGINAL"); // edited to EDITED while suspended
}
```

`Main` runs `LoopAsync("call 1", 30)` and, after it returns, `LoopAsync("call 2", 1)`. The edit is applied during call 1.

| Case | Role | Call 1 ticks after the edit is applied | Call 2 (new call) |
|---|---|---|---|
| `classic` | control | `EDITED` | `call 2 tick 0: EDITED` |
| `runtime-async` | bug | `ORIGINAL` (until the call returns) | `call 2 tick 0: EDITED` |
| `sync` | contrast | `ORIGINAL` (`Thread.Sleep` loop, active frame) | `call 2 tick 0: EDITED` |

Expected: the suspended call resumes in the edited code, as it does with classic async, or Hot Reload says that running invocations keep the old code.

Observed: it keeps ORIGINAL until the call returns, while `dotnet watch` reports "changes applied".

So suspended runtime-async methods behave like synchronous frames on the stack. Long-running async loops keep the old code until restart. New calls to the edited method do get the edit: CI asserts `call 2 tick 0: EDITED` in every case, so the edit does reach runtime-async methods.

## CI

`.github/workflows/repro.yml` runs every case on `ubuntu-24.04` and `macos-26` (6 jobs plus a `verdict` job).

- Each job asserts: the app ran to completion, one process ran, method flags (`IL` or `Async`), "changes applied", the call 1 tick text, and `call 2 tick 0: EDITED`. A job that did not run cannot pass.
- The workflow is green only when the runtime-async bug case shows the bug and the classic control is clean and the sync contrast matches its row.
- The job summary states per case whether the bug was shown or the control is clean. Uploaded artifacts: `watch.log`, `result.json`, the edited `Program.cs`.

## Cause and fix

Roslyn's EnC has no runtime-async handling (no references in the `*EditAndContinue*` folders of `dotnet/roslyn` main at [da9878a](https://github.com/dotnet/roslyn/tree/da9878a16b492563fdcefc4259f2692fc07ddb24)). Hot Reload without a debugger swaps method bodies but does not remap suspended runtime-async continuations, which likely keep the old native code. Visual Studio Edit and Continue with a debugger attached is not covered here.

Fix: none. The fix needs compiler/runtime EnC support for runtime-async methods (tracked in dotnet/roslyn#77954); no user-code workaround short of not enabling `runtime-async=on` applies.

## Versions

SDK 11.0.100 (`global.json`, `rollForward: disable`), runtime 11.0.0, Roslyn 5.12.0-1.26529.118, `<Features>$(Features);runtime-async=on</Features>`.
