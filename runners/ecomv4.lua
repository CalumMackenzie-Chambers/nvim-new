-- eComV4 (classic ASP.NET Web Site). Matches the main checkout and its git worktrees,
-- always building the solution of the root being run from.
local efm = require('runner').efm

local VSWHERE = [[C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe]]
local SCRIPTS = [[C:\Users\Calum\Documents\PowerShell\Scripts\]]

local msbuild_path ---@type string? resolved once per session (until this file changes)

local function msbuild()
  if not msbuild_path then
    local out = vim
      .system(
        { VSWHERE, '-latest', '-requires', 'Microsoft.Component.MSBuild', '-find', [[MSBuild\**\Bin\MSBuild.exe]] },
        { text = true }
      )
      :wait()
    msbuild_path = vim.split(out.stdout or '', '\n', { trimempty = true })[1]
    assert(msbuild_path, 'MSBuild not found via vswhere')
  end
  return msbuild_path
end

---@param name string
---@param configuration string
---@param fast boolean skip the node/npm build target
local function build(name, configuration, fast, default)
  return {
    name = name,
    default = default,
    errorformat = efm.msbuild,
    cmd = function(ctx)
      local argv = {
        msbuild(),
        vim.fs.joinpath(ctx.root, 'eComV4.sln'),
        '/p:Configuration=' .. configuration,
        '/p:GenerateFullPaths=true',
        '/nologo',
        '/v:minimal',
      }
      if fast then
        table.insert(argv, '/p:SkipNodeNpmTarget=true')
      end
      return argv
    end,
  }
end

local function script(name, file)
  return {
    name = name,
    save = false,
    cmd = { 'pwsh', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', SCRIPTS .. file },
  }
end

return {
  name = 'eComV4',
  markers = { 'eComV4.sln' },
  commands = {
    build('Pharm Dev (Fast)', 'Pharm Dev', true, true),
    build('Pharm Dev (Full)', 'Pharm Dev', false),
    build('Pharm Live (Fast)', 'Pharm Live', true),
    build('Pharm Live (Full)', 'Pharm Live', false),
    build('OneVit Build', 'OneVit', true),
    {
      name = 'Designers: check all (eComV4)',
      errorformat = efm.msbuild,
      cmd = function(ctx)
        return { 'webforms', 'designer', '--all', vim.fs.joinpath(ctx.root, 'eComV4'), '--check' }
      end,
    },
    script('Attach IIS Logs', 'attach_iis_logs.ps1'),
    script('Attach IIS Admin Logs', 'attach_iis_admin_logs.ps1'),
    script('Attach IIS Prescribing Logs', 'attach_iis_prescribing_logs.ps1'),
  },
}
