-- File tree (nvim-tree: one plugin, no dependencies).
--   <leader>e  toggle the tree, revealing the current file
--   <leader>u  undo tree, shown in the same left-hand slot
-- In the tree: <CR> open (tree closes), a create (end with / for a folder,
-- a/b/c.ts makes the folders), r rename, d delete, x/c/p cut/copy/paste,
-- H dotfiles, f filter, g? all keys.
-- Renames ask the LSP first (workspace/willRenameFiles), so TypeScript
-- imports are updated when you rename or move a file.

-- Marked files (util/marks.lua): the key that opens them (n/e/o/i) after
-- the name, and a dim • on folders that contain marked files.
local function marks_decorator()
  local Decorator = require('nvim-tree.api').Decorator:extend()
  local keys = { 'n', 'e', 'o', 'i' }
  local is_win = vim.fn.has('win32') == 1
  local function norm(p)
    p = vim.fs.normalize(p)
    return is_win and p:lower() or p
  end

  function Decorator:new()
    self.enabled = true
    self.highlight_range = 'none'
    self.icon_placement = 'after'
    local ok, core = pcall(require, 'nvim-tree.core')
    local root = ok and core.get_cwd() or vim.fn.getcwd()
    self.marks = vim.tbl_map(norm, require('util.marks').paths(root))
  end

  function Decorator:icons(node)
    local path = norm(node.absolute_path)
    local inside
    for i, m in ipairs(self.marks) do
      if m == path then
        return { { str = keys[i] or tostring(i), hl = { 'DiagnosticWarn' } } }
      end
      if not inside and m:sub(1, #path + 1) == path .. '/' then
        inside = true
      end
    end
    if inside then
      return { { str = '•', hl = { 'Comment' } } }
    end
  end

  return Decorator
end

-- Ask language servers to update imports before a file/folder is renamed.
local function lsp_rename_hooks(api)
  local function params(data)
    return { files = { { oldUri = vim.uri_from_fname(data.old_name), newUri = vim.uri_from_fname(data.new_name) } } }
  end
  api.events.subscribe(api.events.Event.WillRenameNode, function(data)
    for _, client in ipairs(vim.lsp.get_clients()) do
      if client:supports_method('workspace/willRenameFiles') then
        local res = client:request_sync('workspace/willRenameFiles', params(data), 2000)
        if res and res.result then
          vim.lsp.util.apply_workspace_edit(res.result, client.offset_encoding)
        end
      end
    end
  end)
  api.events.subscribe(api.events.Event.NodeRenamed, function(data)
    for _, client in ipairs(vim.lsp.get_clients()) do
      if client:supports_method('workspace/didRenameFiles') then
        client:notify('workspace/didRenameFiles', params(data))
      end
    end
  end)
end

return {
  src = 'https://github.com/nvim-tree/nvim-tree.lua',
  deps = { 'https://github.com/nvim-tree/nvim-web-devicons' }, -- icons for tree, fzf, statusline
  setup = function()
    vim.g.loaded_netrw = 1
    vim.g.loaded_netrwPlugin = 1

    local api = require('nvim-tree.api')
    local icons = require('util.icons')
    require('nvim-tree').setup({
      hijack_cursor = true,
      sync_root_with_cwd = true,
      update_focused_file = { enable = true },
      view = { width = 35 },
      renderer = {
        group_empty = true,
        indent_markers = { enable = true },
        -- Like the old neo-tree setup: changed files get a coloured name and
        -- a git symbol on the far right; folders keep their normal colour.
        highlight_git = 'name',
        icons = {
          git_placement = 'right_align',
          glyphs = {
            git = {
              unstaged = vim.trim(icons.git.LineModified),
              staged = icons.git.FileStaged,
              unmerged = icons.git.FileUnmerged,
              renamed = vim.trim(icons.git.FileRenamed),
              untracked = icons.git.FileUntracked,
              deleted = vim.trim(icons.git.FileDeleted),
              ignored = icons.git.FileIgnored,
            },
          },
        },
        decorators = {
          'Git',
          'Open',
          'Hidden',
          'Modified',
          'Bookmark',
          'Diagnostics',
          'Copied',
          marks_decorator(),
          'Cut',
        },
      },
      diagnostics = { enable = true, show_on_dirs = true },
      filters = { dotfiles = false, git_ignored = false, custom = { '^.git$' } },
      actions = { open_file = { quit_on_open = true } },
      on_attach = function(buf)
        api.config.mappings.default_on_attach(buf)
        -- Keep <C-k> for moving between windows (lua/config/keymaps.lua).
        pcall(vim.keymap.del, 'n', '<C-k>', { buffer = buf })
        vim.keymap.set('n', 'i', api.node.show_info_popup, { buffer = buf, desc = 'Info' })
      end,
    })
    lsp_rename_hooks(api)

    -- highlight_git = 'name' colours folders too; keep folder names plain.
    local function plain_folders()
      for _, kind in ipairs({ 'Deleted', 'Dirty', 'Ignored', 'Merge', 'New', 'Renamed', 'Staged' }) do
        vim.api.nvim_set_hl(0, 'NvimTreeGitFolder' .. kind .. 'HL', { link = 'NvimTreeFolderName' })
      end
    end
    plain_folders()
    vim.api.nvim_create_autocmd('ColorScheme', { callback = plain_folders })

    vim.keymap.set('n', '<leader>e', function()
      api.tree.toggle({ find_file = true, focus = true })
    end, { desc = 'File tree' })

    vim.cmd.packadd('nvim.undotree') -- built into Neovim, opt-in
    vim.keymap.set('n', '<leader>u', function()
      if vim.bo.filetype ~= 'nvim-undotree' then
        api.tree.close()
      end
      require('undotree').open({ command = 'topleft 35vnew' })
    end, { desc = 'Undo tree' })

    vim.api.nvim_create_autocmd('User', {
      pattern = 'MarksChanged',
      callback = function()
        api.tree.reload()
      end,
    })
  end,
}
