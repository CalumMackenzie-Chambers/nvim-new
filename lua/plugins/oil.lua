-- File explorer: edit a directory like a buffer (rename = edit the line,
-- delete = dd, create = type a new line), then :w to apply.
-- Also sends LSP workspace/willRenameFiles, so TypeScript imports update
-- when you move/rename files here.
return {
  src = 'https://github.com/stevearc/oil.nvim',
  setup = function()
    require('oil').setup({
      default_file_explorer = true,
      view_options = { show_hidden = true },
      lsp_file_methods = { enabled = true, autosave_changes = 'unmodified' },
      keymaps = {
        -- Keep <C-h>/<C-l> for window navigation (lua/config/keymaps.lua).
        ['<C-h>'] = false,
        ['<C-l>'] = false,
        ['<C-x>'] = { 'actions.select', opts = { horizontal = true } },
        ['gR'] = 'actions.refresh',
        ['q'] = 'actions.close',
      },
    })

    vim.keymap.set('n', '-', '<cmd>Oil<cr>', { desc = 'Open parent directory' })
    vim.keymap.set('n', '<leader>e', function()
      if vim.bo.filetype == 'oil' then require('oil').close() else require('oil').open() end
    end, { desc = 'Explorer (oil) toggle' })

    -- Show marked files (util/marks.lua) at the end of their line with the key
    -- that opens them (n/e/o/i), and a dim '•' on folders that contain marks.
    local ns = vim.api.nvim_create_namespace('oil_marks')
    local keys = { 'n', 'e', 'o', 'i' }
    local is_win = vim.fn.has('win32') == 1
    local function norm(p)
      p = vim.fs.normalize(p)
      return is_win and p:lower() or p
    end

    local function decorate(buf)
      if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= 'oil' then return end
      vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
      local oil = require('oil')
      local dir = oil.get_current_dir(buf)
      if not dir then return end
      local marks = vim.tbl_map(norm, require('util.marks').paths(dir))
      for lnum = 1, vim.api.nvim_buf_line_count(buf) do
        local entry = oil.get_entry_on_line(buf, lnum)
        if entry and entry.name ~= '..' then
          local path = norm(vim.fs.joinpath(dir, entry.name))
          local text
          for i, m in ipairs(marks) do
            if m == path then
              text = { ' ' .. (keys[i] or i), 'DiagnosticWarn' }
              break
            elseif not text and m:sub(1, #path + 1) == path .. '/' then
              text = { ' •', 'Comment' }
            end
          end
          if text then
            vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, { virt_text = { text } })
          end
        end
      end
    end

    vim.api.nvim_create_autocmd('User', {
      pattern = { 'OilEnter', 'OilActionsPost', 'MarksChanged' },
      callback = function()
        vim.schedule(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            decorate(vim.api.nvim_win_get_buf(win))
          end
        end)
      end,
    })
  end,
}
