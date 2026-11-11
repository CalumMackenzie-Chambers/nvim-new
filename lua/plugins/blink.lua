return {
  src = 'https://github.com/saghen/blink.cmp',
  -- Track the latest tagged release; blink ships prebuilt fuzzy matchers per tag.
  version = vim.version.range('*'),
  deps = {
    'https://github.com/rafamadriz/friendly-snippets',
    'https://github.com/xzbdmw/colorful-menu.nvim',
  },
  setup = function()
    local icons = require('util.icons')

    -- WebForms markup: the webforms server completes attribute names after a
    -- space and values straight after `="` (handlers, enums, IDs), which blink
    -- blocks by default. Inside those values html offers JavaScript keywords
    -- (it treats On* as script), so only webforms' items are kept there.
    local function aspx()
      return vim.bo.filetype == 'aspx'
    end
    local function in_aspx_attr_value(ctx)
      return vim.bo[ctx.bufnr].filetype == 'aspx' and ctx.line:sub(1, ctx.cursor[2]):match('=%s*["\'][^"\']*$') ~= nil
    end
    -- `</` or a self-closing `/` (not a path inside a value such as Src="~/"):
    -- webforms offers the end tag; html's duplicate, file paths and snippets are noise.
    local function aspx_tag_slash(ctx)
      return vim.bo[ctx.bufnr].filetype == 'aspx'
        and ctx.line:sub(1, ctx.cursor[2]):match('/$') ~= nil
        and not in_aspx_attr_value(ctx)
    end
    -- Inside <% %>, <%= %>, <%# %>, <%$ %> (the last `<%` before the cursor,
    -- within 100 lines, is not yet closed): VB from webforms, not html or snippets.
    local function in_aspx_code(ctx)
      if vim.bo[ctx.bufnr].filetype ~= 'aspx' then
        return false
      end
      local row = ctx.cursor[1]
      local lines = vim.api.nvim_buf_get_lines(ctx.bufnr, math.max(0, row - 100), row - 1, false)
      lines[#lines + 1] = ctx.line:sub(1, ctx.cursor[2])
      local text = table.concat(lines, '\n')
      local open, close
      for s in text:gmatch('()<%%') do
        open = s
      end
      for s in text:gmatch('()%%>') do
        close = s
      end
      return open ~= nil and (close == nil or close < open) and not text:find('^<%%[@-]', open) -- directives and <%-- comments --%>
    end
    local function webforms_only(ctx)
      return in_aspx_attr_value(ctx) or aspx_tag_slash(ctx) or in_aspx_code(ctx)
    end

    require('blink.cmp').setup({
      appearance = {
        use_nvim_cmp_as_default = false,
        nerd_font_variant = 'mono',
        kind_icons = {
          Text = icons.kind.Text,
          Method = icons.kind.Method,
          Function = icons.kind.Function,
          Constructor = icons.kind.Constructor,
          Field = icons.kind.Field,
          Variable = icons.kind.Variable,
          Class = icons.kind.Class,
          Interface = icons.kind.Interface,
          Module = icons.kind.Module,
          Property = icons.kind.Property,
          Unit = icons.kind.Unit,
          Value = icons.kind.Value,
          Enum = icons.kind.Enum,
          Keyword = icons.kind.Keyword,
          Snippet = icons.kind.Snippet,
          Color = icons.kind.Color,
          File = icons.kind.File,
          Reference = icons.kind.Reference,
          Folder = icons.kind.Folder,
          EnumMember = icons.kind.EnumMember,
          Constant = icons.kind.Constant,
          Struct = icons.kind.Struct,
          Event = icons.kind.Event,
          Operator = icons.kind.Operator,
          TypeParameter = icons.kind.TypeParameter,
        },
      },

      completion = {
        accept = {
          -- aspx: handler names (OnClick="btnSave_Click") are Methods but take no ().
          auto_brackets = { enabled = true, blocked_filetypes = { 'aspx' } },
        },
        menu = {
          border = 'rounded',
          winhighlight = 'Normal:Normal,FloatBorder:Normal,CursorLine:PmenuSel,Search:None',
          min_width = 60,
          draw = {
            columns = { { 'kind_icon' }, { 'label', gap = 1 } },
            components = {
              label = {
                text = function(ctx)
                  return require('colorful-menu').blink_components_text(ctx)
                end,
                highlight = function(ctx)
                  return require('colorful-menu').blink_components_highlight(ctx)
                end,
              },
            },
          },
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
          window = {
            border = 'rounded',
            winhighlight = 'Normal:Normal,FloatBorder:Normal,EndOfBuffer:Normal',
          },
        },
        ghost_text = { enabled = false },
        trigger = {
          -- Space only inside a tag (`<asp:Button |`): unblocking it everywhere
          -- also fires on indentation and loses html's tag list.
          show_on_blocked_trigger_characters = function()
            local before = vim.api.nvim_get_current_line():sub(1, vim.fn.col('.') - 1)
            if aspx() and before:match('<[%w_:%-]+[^<>]*%s$') then
              return { '\n', '\t' }
            end
            return { ' ', '\n', '\t' }
          end,
        },
      },

      sources = {
        default = { 'lsp', 'path', 'snippets', 'buffer' },
        providers = {
          lsp = {
            transform_items = function(ctx, items)
              if not webforms_only(ctx) then
                return items
              end
              local webforms = vim.tbl_filter(function(item)
                return item.client_name == 'webforms'
              end, items)
              return #webforms > 0 and webforms or items
            end,
          },
          snippets = {
            should_show_items = function(ctx)
              return not webforms_only(ctx)
            end,
          },
          path = {
            should_show_items = function(ctx)
              return not aspx_tag_slash(ctx)
            end,
          },
        },
      },

      keymap = {
        preset = 'default',
        -- Accepting an attribute in aspx (OnClick, TextMode) leaves the cursor
        -- in its empty value: open the menu again for the handlers/values.
        ['<C-y>'] = {
          function(cmp)
            return cmp.select_and_accept({
              callback = function()
                local before = vim.api.nvim_get_current_line():sub(1, vim.fn.col('.') - 1)
                if aspx() and before:match('=["\']$') then
                  cmp.show()
                end
              end,
            })
          end,
          'fallback',
        },
      },
    })
  end,
}
