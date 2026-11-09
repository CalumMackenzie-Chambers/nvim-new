-- :checkhealth tools
--
-- Every external tool this config uses, grouped by language. A missing tool
-- is an ERROR when the current project (or an open buffer) needs it, and
-- just INFO otherwise, so the report reads as "what do I need to install to
-- work on *this* repo".
local M = {}
local h = vim.health
local tools = require('tools')

local function run(cmd)
  local ok, res = pcall(function()
    return vim.system(cmd, { text = true }):wait(10000)
  end)
  return ok and res.code == 0 and vim.trim(res.stdout or '') or nil
end

local function open_filetypes()
  local fts = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == '' then
      fts[vim.bo[buf].filetype] = true
    end
  end
  return fts
end

-- Extra checks that aren't "is it on PATH".
local extras = {
  ['Web (TypeScript, Astro, Solid, Tailwind)'] = function()
    local node = tools.node()
    local version = node and run({ node, '--version' })
    if version then
      local v = vim.version.parse(version)
      if v and v.major < 22 then
        h.error(('Node %s is too old for the language servers (need >= 22)'):format(version), {
          'fnm install --lts && fnm default lts-latest',
        })
      else
        h.ok('language servers run with Node ' .. version .. ' (fnm default, whatever the project .nvmrc says)')
      end
    end
  end,
  ['.NET (C#, Razor/Blazor, Avalonia)'] = function()
    local runtimes = run({ 'dotnet', '--list-runtimes' })
    if not runtimes then
      return
    end
    if runtimes:match('Microsoft%.NETCore%.App 10%.') then
      h.ok('.NET 10 runtime (needed by roslyn-language-server, vb-ls, webforms)')
    else
      h.error('.NET 10 runtime missing (roslyn-language-server, vb-ls and webforms need it)', {
        vim.fn.has('win32') == 1 and 'winget install Microsoft.DotNet.SDK.10'
          or 'dotnet-sdk-10.0 (package manager), or dotnet-install.sh --channel 10.0',
      })
    end
    local sdks = run({ 'dotnet', '--list-sdks' })
    if sdks then
      local list = vim.tbl_map(function(l)
        return l:match('^(%S+)')
      end, vim.split(sdks, '\n', { trimempty = true }))
      h.info('SDKs: ' .. table.concat(list, ', '))
    end
  end,
}

function M.check()
  local root = vim.fs.root(0, '.git') or vim.fn.getcwd()
  local fts = open_filetypes()
  h.start('Project')
  h.info('root: ' .. root)
  h.info('install/update everything: ' .. tools.script)

  for _, group in ipairs(tools.groups) do
    local by_ft = vim.iter(group.fts or {}):any(function(ft)
      return fts[ft]
    end)
    local needed = group.always or by_ft or (group.project and group.project(root))
    h.start(group.name .. (group.always and '' or needed and ' (used here)' or ' (not used here)'))
    for _, tool in ipairs(group.tools) do
      local path = tools.find(tool)
      local label = ('%s: %s'):format(tool.exe, tool.why)
      if path then
        h.ok(('%s\n%s'):format(label, path))
      elseif needed and not tool.optional then
        h.error(label .. ' (not installed)', tools.install_lines(tool))
      elseif needed then
        h.warn(label .. ' (optional, not installed)', tools.install_lines(tool))
      else
        h.info(label .. ' (not installed; install: ' .. table.concat(tools.install_lines(tool), ' ') .. ')')
      end
    end
    if needed and extras[group.name] then
      extras[group.name]()
    end
  end
end

return M
