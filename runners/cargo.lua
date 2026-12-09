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

return {
  name = 'cargo',
  match = function(root)
    if vim.uv.fs_stat(vim.fs.joinpath(root, 'Cargo.toml')) then
      return true
    end
    local file = vim.api.nvim_buf_get_name(0)
    return file ~= '' and vim.fs.root(file, 'Cargo.toml') ~= nil
  end,
  commands = {
    cargo('cargo run', { 'run', '--message-format=short' }, { default = true, efm = efm_errors }),
    cargo('cargo run --release', { 'run', '--release', '--message-format=short' }, { efm = efm_errors }),
    cargo('cargo build', { 'build', '--message-format=short' }),
    cargo('cargo check', { 'check', '--all-targets', '--message-format=short' }),
    cargo('cargo clippy', { 'clippy', '--all-targets', '--message-format=short' }),
    cargo('cargo test', { 'test', '--message-format=short' }),
    cargo('cargo doc --open', { 'doc', '--open' }, { efm = false }),
  },
}
