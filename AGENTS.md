# Rules for this copy (read first)
Roblox ocean-survival game, Luau, synced by Rojo (default.project.json maps src/). This is an isolated copy; the owner merges your work later.
- Work only inside this folder. No network, no installs, no git commits/branches (the reviewer commits). Never touch other folders. Don't use any issue tracker or timer.
- Read the real code before editing. Make the smallest change that fully solves the task; match the style, comments language (Russian) and helpers of neighbouring code. No unrelated refactors or reformatting. Player-visible text is Russian unless the file localises otherwise.
- Do not weaken, delete or skip existing tests. Do not hide failures.
- Files must stay UTF-8 WITHOUT BOM and keep their existing line endings. Do not write Luau through PowerShell Out-File/Set-Content.
- Luau limit: 200 locals per function (including the main chunk). Big scripts here are close to it; prefer a new module or a `do` block.
- The raft PrimaryPart has rotated axes: its local Y points sideways. Never assume raft.CFrame.UpVector is world up.
- UIStroke on a frame/button needs ApplyStrokeMode.Border.
- Server decides everything that gives money, items, workers or damage; never trust client numbers. Never read/write a DataStore key format in a way that breaks old saves; new save fields need defaults.
- Files named with "Diver"/monolith and `AfterlifeAssets` are out of scope.
- src is the code only; models placed by hand in the .rbxl are not visible. If the cause depends on an object you can't see, say so instead of guessing; make the code robust to it if that is honest.
- Checks: `./bin/lune.exe run bin/compile.luau <changed files>` must print OK for each. Where logic can be separated, put it in a pure ModuleScript and add a test in tests/ in the style of the existing ones, run with `./bin/lune.exe run tests/<name>.luau`.
- You cannot run Roblox. Never claim something was seen working in the game.
Final answer (Russian, short): причина; что изменено (файлы); какие проверки запущены и их результат; что не проверено; что проверить руками в Studio (шаги); вопросы владельцу.
