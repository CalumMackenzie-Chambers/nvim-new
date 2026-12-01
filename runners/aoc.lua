-- Advent of Code solutions (~/projects/aoc-solutions): wraps its aoc.ps1 helper.
-- The day comes from the file you're editing (…/2026/day-03/main.zig → day 3),
-- otherwise aoc.ps1 picks the latest unlocked day.
--   <leader>rd  run on input.txt         <leader><leader>  pick: example, test, check, bench, submit…
--   <leader>rr  rerun the last one       compile errors land in quickfix (zig, dotnet, elixir, ruby, rustc)
local efm = table.concat({
  [[%f:%l:%c: %trror: %m]], -- zig + zig cc:  main.zig:36:12: error: use of undeclared identifier
  [[%f:%l:%c: %tote: %m]],
  [[%f:%l:%c: %tarning: %m]],
  [[%E%trror%m,%C %#--> %f:%l:%c,%-C%.%#]], -- rustc: error[E0425]: …  /  --> main.rs:3:5
  [[%f(%l\,%c): %trror %m]], -- dotnet (C#/F#): Program.cs(12,5): error CS0103: …
  [[%f(%l\,%c): %tarning %m]],
  [[%.%#└─ %f:%l:%c: %m]], -- elixir: └─ main.exs:5:3: Day.part1/1
  [[%.%#└─ %f:%l: %m]],
  [[%f:%l:in %m]], -- ruby: main.rb:3:in 'part1': undefined local variable … (NameError)
  [[%-G%.%#]],
}, ',')

-- The folder of the file being edited when it's a day (…/day-03) or one of its
-- variants (…/day-03/golf); aoc.ps1 works out the day and variant from it.
local function day_dir(ctx)
  local dir = ctx.file ~= '' and vim.fs.dirname(ctx.file) or nil
  if dir and (dir:match('[/\\]day%-%d+$') or dir:match('[/\\]day%-%d+[/\\][^/\\]+$')) then
    return dir
  end
end

---@param name string
---@param args string[] aoc.ps1 arguments
---@param opts? { default?: boolean, efm?: boolean, save?: boolean, from_root?: boolean }
local function aoc(name, args, opts)
  opts = opts or {}
  return {
    name = name,
    default = opts.default,
    save = opts.save,
    errorformat = opts.efm ~= false and efm or nil,
    cmd = function(ctx)
      -- Run inside the day folder: aoc.ps1 takes the day from its cwd, and zig's relative
      -- error paths (main.zig:3:5) then resolve for quickfix. The runner reads ctx.cwd after this.
      ctx.cwd = (not opts.from_root and day_dir(ctx)) or ctx.root
      local argv = { 'pwsh', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', vim.fs.joinpath(ctx.root, 'aoc.ps1') }
      vim.list_extend(argv, args)
      return argv
    end,
  }
end

return {
  name = 'AoC',
  match = function(root)
    return vim.uv.fs_stat(vim.fs.joinpath(root, 'aoc.ps1')) ~= nil
      and vim.uv.fs_stat(vim.fs.joinpath(root, 'templates')) ~= nil
  end,
  commands = {
    aoc('AoC: run (input.txt)', { 'run' }, { default = true }),
    aoc('AoC: run example.txt', { 'run', '-Example' }),
    aoc('AoC: run release build', { 'run', '-Release' }),
    aoc('AoC: test', { 'test' }),
    aoc('AoC: check against answers.txt', { 'check' }),
    aoc('AoC: bench', { 'bench' }),
    aoc('AoC: accept answers (after AoC says ✓)', { 'accept' }),
    aoc('AoC: submit to dashboard', { 'submit' }, { efm = false }),
    aoc('AoC: open puzzle', { 'open' }, { efm = false, save = false }),
    -- new day from a template (today's day; it won't overwrite an existing solution)
    aoc('AoC: new day: Zig', { 'new', '-Lang', 'zig' }, { efm = false, save = false, from_root = true }),
    aoc('AoC: new day: C#', { 'new', '-Lang', 'csharp' }, { efm = false, save = false, from_root = true }),
    aoc('AoC: new day: F#', { 'new', '-Lang', 'fsharp' }, { efm = false, save = false, from_root = true }),
    aoc('AoC: new day: Elixir', { 'new', '-Lang', 'elixir' }, { efm = false, save = false, from_root = true }),
    aoc('AoC: new day: Ruby', { 'new', '-Lang', 'ruby' }, { efm = false, save = false, from_root = true }),
  },
}
