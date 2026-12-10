-- Rust / cargo projects: applies when the project root (or the file being edited,
-- for crates nested in a bigger repo) has a Cargo.toml.
--   <leader>rd  cargo run      <leader><leader>  pick: build, check, clippy, test, release…
--   <leader>rr  rerun the last one; errors/warnings (and failed test panics) land in quickfix
--
-- Commands run from the workspace root (where Cargo.lock lives) because rustc
-- reports paths relative to it; --message-format=short keeps them on one line.

-- `file:line:col: error: msg` (short format) + `panicked at file:line:col:` (tests).
local efm_all = table.concat({
  [[%f:%l:%c: %trror: %m]],
  [[%f:%l:%c: %tarning: %m]],
  [[%E%.%#panicked at %f:%l:%c:,%Z%m]],
  [[%-G%.%#]],
}, ',')
-- `cargo run`: only errors, so warnings don't replace the program's output split.
local efm_errors = table.concat({
  [[%f:%l:%c: %trror: %m]],
  [[%E%.%#panicked at %f:%l:%c:,%Z%m]],
  [[%-G%.%#]],
}, ',')

local function crate_root(ctx)
  local from = ctx.file ~= '' and ctx.file or ctx.root
  return vim.fs.root(from, 'Cargo.lock') or vim.fs.root(from, 'Cargo.toml') or ctx.root
end

---@param name string
---@param args string[] cargo arguments
---@param opts? { default?: boolean, efm?: string|false }
local function cargo(name, args, opts)
  opts = opts or {}
  return {
    name = name,
    default = opts.default,
    errorformat = opts.efm == nil and efm_all or opts.efm or nil,
    cmd = function(ctx)
      ctx.cwd = crate_root(ctx) -- the runner reads ctx.cwd after this
      return vim.list_extend({ 'cargo' }, args)
    end,
  }
end

-- Aliases from <workspace>/.cargo/config.toml (or config), e.g. `dev = "run --features dev"`.
-- Only the simple `name = "..."` and `name = ["...", ...]` forms are read.
---@return { name: string, expands: string }[]
local function aliases(dir)
  local out = {}
  for _, file in ipairs({ 'config.toml', 'config' }) do
    local path = vim.fs.joinpath(dir, '.cargo', file)
    local ok, lines = pcall(vim.fn.readfile, path)
    if ok and vim.uv.fs_stat(path) then
      local in_alias = false
      for _, line in ipairs(lines) do
        local section = line:match('^%s*%[([^%]]+)%]')
        if section then
          in_alias = vim.trim(section) == 'alias'
        elseif in_alias and not line:match('^%s*#') then
          local name, value = line:match('^%s*([%w_-]+)%s*=%s*(.-)%s*$')
          if name then
            local expands = value:match('^"(.-)"') or value:match("^'(.-)'")
            if not expands and value:match('^%[') then
              local parts = {}
              for part in value:gmatch('"(.-)"') do
                table.insert(parts, part)
              end
              expands = table.concat(parts, ' ')
            end
            if expands then
              table.insert(out, { name = name, expands = expands })
            end
          end
        end
      end
      return out -- cargo prefers config.toml when both exist
    end
  end
  return out
end

local builtin = {
  cargo('cargo run', { 'run', '--message-format=short' }, { default = true, efm = efm_errors }),
  cargo('cargo run --release', { 'run', '--release', '--message-format=short' }, { efm = efm_errors }),
  cargo('cargo build', { 'build', '--message-format=short' }),
  cargo('cargo check', { 'check', '--all-targets', '--message-format=short' }),
  cargo('cargo clippy', { 'clippy', '--all-targets', '--message-format=short' }),
  cargo('cargo test', { 'test', '--message-format=short' }),
  cargo('cargo doc --open', { 'doc', '--open' }, { efm = false }),
}

return {
  name = 'cargo',
  match = function(root)
    if vim.uv.fs_stat(vim.fs.joinpath(root, 'Cargo.toml')) then
      return true
    end
    local file = vim.api.nvim_buf_get_name(0)
    return file ~= '' and vim.fs.root(file, 'Cargo.toml') ~= nil
  end,
  commands = function(root)
    local file = vim.api.nvim_buf_get_name(0)
    local dir = crate_root({ root = root, file = vim.bo.buftype == '' and file or '' })
    local cmds = vim.list_extend({}, builtin)
    for _, a in ipairs(aliases(dir)) do
      -- Skip --message-format when the alias ends in `--` (e.g. `run -p x --`): it would reach the program.
      local words = vim.split(a.expands, '%s+', { trimempty = true })
      local runs = words[1] == 'run' or words[1] == 'r'
      local args = { a.name }
      if not vim.tbl_contains(words, '--') then
        table.insert(args, '--message-format=short')
      end
      local cmd = cargo('cargo ' .. a.name, args, { efm = runs and efm_errors or nil })
      cmd.desc = a.expands
      table.insert(cmds, cmd)
    end
    return cmds
  end,
}
