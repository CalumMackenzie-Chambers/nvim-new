-- vb-ls >= 0.4.0 (CoolCoderSuper/vb-ls): a patched fork of Microsoft's Roslyn
-- language server with Visual Basic support. Install/upgrade:
--   dotnet tool update -g vb-ls        (needs the .NET 10 runtime)
--
-- It speaks the same protocol as roslyn.nvim's server: after `initialize` the
-- client must send `solution/open` (or `project/open`), and the server tells
-- us when loading is done via `workspace/projectInitializationComplete`.
--
-- None of the 0.3.0 workarounds are needed any more: the solution comes from
-- solution/open (not the process cwd), and the bundled BuildHost loads classic
-- WebForms .vbproj files with VS 18 + VS 2022 Build Tools side by side, so the
-- VSINSTALLDIR/VSCMD_VER env pinning is gone.

local function is_sln(name) return name:match('%.slnx?$') ~= nil end
local function is_proj(name) return name:match('%.vbproj$') ~= nil or name:match('%.csproj$') ~= nil end

-- Pick the .sln in `root` that references the buffer's nearest project
-- (eComV4 has both eComV4.sln and Deploy.sln at the root).
local function pick_solution(root, bufnr)
  local slns = {}
  for name, type in vim.fs.dir(root) do
    if type == 'file' and is_sln(name) then table.insert(slns, vim.fs.joinpath(root, name)) end
  end
  if #slns <= 1 then return slns[1] end

  local fname = vim.api.nvim_buf_get_name(bufnr)
  local proj_dir = vim.fs.root(fname, is_proj)
  if proj_dir then
    for name, type in vim.fs.dir(proj_dir) do
      if type == 'file' and is_proj(name) then
        for _, sln in ipairs(slns) do
          local text = table.concat(vim.fn.readfile(sln), '\n')
          if text:find(name, 1, true) then return sln end
        end
      end
    end
  end
  -- Fall back to the solution named after the root folder, then the first one.
  local base = vim.fs.basename(root):lower()
  for _, sln in ipairs(slns) do
    if vim.fs.basename(sln):lower():match('^' .. vim.pesc(base) .. '%.') then return sln end
  end
  return slns[1]
end

-- vb-ls ignores the project's <NoWarn> list, which VS and Rider honour (the
-- default WAP template suppresses 42016, 42019 and others). Read it from the
-- nearest .vbproj and drop those diagnostics, so nvim shows what VS shows.
-- Cached per project; restart nvim after editing <NoWarn>.
local nowarn_cache = {}

local function nowarn_for(fname)
  local proj_dir = vim.fs.root(fname, is_proj)
  if not proj_dir then return {} end
  if nowarn_cache[proj_dir] then return nowarn_cache[proj_dir] end
  local codes = {}
  for name, type in vim.fs.dir(proj_dir) do
    if type == 'file' and is_proj(name) then
      for _, line in ipairs(vim.fn.readfile(vim.fs.joinpath(proj_dir, name))) do
        local list = line:match('<NoWarn>(.-)</NoWarn>')
        for code in (list or ''):gmatch('%d+') do
          codes['BC' .. code] = true
        end
      end
    end
  end
  nowarn_cache[proj_dir] = codes
  return codes
end

local function drop_nowarn(uri, items)
  if not items or #items == 0 then return items end
  local codes = nowarn_for(vim.uri_to_fname(uri))
  if next(codes) == nil then return items end
  return vim.tbl_filter(function(d) return not codes[tostring(d.code)] end, items)
end

return {
  cmd = {
    'vb-ls',
    '--logLevel=Information',
    '--extensionLogDirectory=' .. vim.fs.dirname(vim.lsp.log.get_filename()),
    '--stdio',
  },
  filetypes = { 'vbnet' },

  -- root_markers can't glob, so match by extension: prefer the .sln folder,
  -- then the project folder.
  root_dir = function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    local root = vim.fs.root(fname, is_sln) or vim.fs.root(fname, is_proj)
    if root then on_dir(root) end
  end,

  -- Roslyn keys VB documents off languageId "vb" (Neovim would send "vbnet").
  get_language_id = function() return 'vb' end,

  -- Roslyn registers its pull-diagnostic sources dynamically.
  capabilities = {
    textDocument = { diagnostic = { dynamicRegistration = true } },
  },

  -- Each didChange re-pulls every diagnostic source. On a 7.5k-line file the
  -- compiler source returns ~2k items (~650KB) per pull, so batch keystrokes.
  -- Must live here, not in a FileType autocmd: changetracking reads it when a
  -- client attaches to a buffer.
  flags = { debounce_text_changes = 500 },

  on_init = function(client)
    local root = client.config.root_dir
    if not root then return end
    local sln = pick_solution(root, vim.api.nvim_get_current_buf())
    if sln then
      client:notify('solution/open', { solution = vim.uri_from_fname(sln) })
      return
    end
    local projects = {}
    for name, type in vim.fs.dir(root) do
      if type == 'file' and is_proj(name) then
        table.insert(projects, vim.uri_from_fname(vim.fs.joinpath(root, name)))
      end
    end
    if #projects > 0 then client:notify('project/open', { projects = projects }) end
  end,

  handlers = {
    ['textDocument/diagnostic'] = function(err, result, ctx)
      if result and result.items then
        result.items = drop_nowarn(ctx.params.textDocument.uri, result.items)
      end
      return vim.lsp.diagnostic.on_diagnostic(err, result, ctx)
    end,
    ['textDocument/publishDiagnostics'] = function(err, result, ctx)
      if result and result.diagnostics then
        result.diagnostics = drop_nowarn(result.uri, result.diagnostics)
      end
      return vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
    end,

    -- Diagnostics pulled before the solution finished loading are stale (only
    -- the analyzer subset), so re-pull once loading is done. Neovim's own
    -- on_refresh() can't be used: Roslyn advertises workspace diagnostics, so
    -- it would take the workspace/diagnostic path and skip open buffers.
    ['workspace/projectInitializationComplete'] = function(_, _, ctx)
      vim.schedule(function()
        local client = vim.lsp.get_client_by_id(ctx.client_id)
        if not client then return end
        -- _refresh is private Neovim API; if it ever disappears, diagnostics
        -- still appear after the first edit, they just aren't pre-filled.
        local refresh = vim.lsp.diagnostic._refresh
        if type(refresh) ~= 'function' then return end
        for bufnr in pairs(client.attached_buffers) do
          pcall(refresh, bufnr, client.id)
        end
      end)
      return vim.NIL
    end,
  },
}
