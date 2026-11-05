-- :checkhealth vb_ls
--
-- vb-ls >= 0.4.0 is a fork of Microsoft's Roslyn language server with VB
-- support. It needs the .NET 10 runtime and loads solutions itself (via
-- `solution/open`), so the old Build Tools / VSCMD_VER checks are gone.
local M = {}
local h = vim.health

local function run(cmd)
  local ok, res = pcall(function()
    return vim.system(cmd, { text = true }):wait()
  end)
  if not ok or res.code ~= 0 then
    return nil
  end
  return vim.trim(res.stdout or '')
end

function M.check()
  h.start('vb-ls executable')
  local exe = vim.fn.exepath('vb-ls')
  if exe == '' then
    h.error('vb-ls not found on PATH', { 'dotnet tool install -g vb-ls' })
  else
    h.ok('found: ' .. exe)
    local list = run({ 'dotnet', 'tool', 'list', '-g' }) or ''
    local version = list:match('\nvb%-ls%s+(%S+)')
    if not version then
      h.warn('could not read the vb-ls version from `dotnet tool list -g`')
    elseif vim.version.lt(vim.version.parse(version), { 0, 4, 0 }) then
      h.error(
        ('vb-ls %s is too old; lsp/vb_ls.lua targets >= 0.4.0'):format(version),
        { 'dotnet tool update -g vb-ls' }
      )
    else
      h.ok('version ' .. version)
    end
  end

  h.start('.NET runtime')
  local runtimes = run({ 'dotnet', '--list-runtimes' })
  if not runtimes then
    h.error('`dotnet` not found or failed')
  elseif runtimes:match('Microsoft%.NETCore%.App 10%.') then
    h.ok('.NET 10 runtime present')
  else
    h.error('.NET 10 runtime missing (vb-ls 0.4 needs it)')
  end

  h.start('Active clients')
  local clients = vim.lsp.get_clients({ name = 'vb_ls' })
  if #clients == 0 then
    h.info('no vb_ls client running (open a .vb file inside a solution)')
  end
  for _, c in ipairs(clients) do
    h.ok(('client %d, root %s, %d buffer(s)'):format(c.id, c.root_dir or '?', vim.tbl_count(c.attached_buffers)))
  end
end

return M
