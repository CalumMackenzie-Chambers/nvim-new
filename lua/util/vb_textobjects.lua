-- mini.ai text objects for VB.NET without treesitter (there is no VB parser,
-- and the files are huge anyway). Relies on VB being auto-indented by
-- VS/Rider: a block's `End X` sits at the same indentation as its opener.
--
--   af/if  Sub / Function / Property / Operator / Event (af includes the
--          ''' doc comments and <Attributes> above it)
--   ac/ic  Class / Module / Structure / Interface / Enum
--   ao/io  If...Then / For / For Each / While / Do / Select / Try / With /
--          Using / SyncLock
local M = {}

local MODIFIERS = {}
for _, w in ipairs({
  'public',
  'private',
  'protected',
  'friend',
  'shared',
  'overrides',
  'overridable',
  'overloads',
  'notoverridable',
  'mustoverride',
  'async',
  'iterator',
  'partial',
  'shadows',
  'readonly',
  'writeonly',
  'default',
  'static',
  'widening',
  'narrowing',
  'custom',
  'mustinherit',
  'notinheritable',
}) do
  MODIFIERS[w] = true
end

-- opener word -> list of accepted closing word sequences
local KINDS = {
  member = {
    sub = { 'end sub' },
    ['function'] = { 'end function' },
    property = { 'end property' },
    operator = { 'end operator' },
    event = { 'end event' },
  },
  type = {
    class = { 'end class' },
    module = { 'end module' },
    structure = { 'end structure' },
    interface = { 'end interface' },
    enum = { 'end enum' },
  },
  block = {
    ['if'] = { 'end if' },
    ['for'] = { 'next' },
    ['while'] = { 'end while' },
    ['do'] = { 'loop' },
    select = { 'end select' },
    try = { 'end try' },
    with = { 'end with' },
    using = { 'end using' },
    synclock = { 'end synclock' },
  },
}

-- Lowercased code with strings blanked and the trailing comment removed.
local function code(line)
  local s = line:gsub('"[^"]*"', '""'):gsub("'.*$", ''):gsub('%s+$', '')
  return s:lower()
end

local function indent(line)
  return line:match('^%s*')
end

local function words(s)
  local t = {}
  for w in s:gmatch('[%w_]+') do
    t[#t + 1] = w
  end
  return t
end

-- Returns the opener keyword if `line` opens a block of `kind`.
local function opener(kind, line)
  local c = code(line)
  local w = words(c)
  local i = 1
  if kind ~= 'block' then
    while w[i] and MODIFIERS[w[i]] do
      i = i + 1
    end
  end
  local kw = w[i]
  if not kw or not KINDS[kind][kw] then
    return nil
  end
  if kind == 'member' then
    -- abstract members, Declare and `Event X As ...` declarations have no body
    for j = 1, i - 1 do
      if w[j] == 'mustoverride' then
        return nil
      end
    end
    if kw == 'event' and w[1] ~= 'custom' and w[i - 1] ~= 'custom' then
      return nil
    end
  end
  if kind == 'block' then
    if kw == 'if' and not c:match('then$') then
      return nil
    end -- single-line If
    if kw == 'select' and w[i + 1] ~= 'case' then
      return nil
    end
  end
  return kw
end

local function closes(kw, kind, line)
  local c = code(line):gsub('^%s+', '')
  for _, closer in ipairs(KINDS[kind][kw]) do
    if c == closer or c:sub(1, #closer + 1) == closer .. ' ' then
      return true
    end
  end
  return false
end

local function find_blocks(kind, lines)
  local blocks = {}
  for i, line in ipairs(lines) do
    local kw = opener(kind, line)
    if kw then
      local ind = indent(line)
      for j = i + 1, #lines do
        local l = lines[j]
        if l:match('%S') then
          local lind = indent(l)
          if #lind < #ind then
            break
          end -- left the enclosing scope
          if lind == ind then
            if closes(kw, kind, l) then
              blocks[#blocks + 1] = { i, j }
              break
            end
            -- a sibling member at the same indent => this one had no body
            -- (e.g. auto-property `Public Property X As Integer`)
            if kind == 'member' and opener('member', l) then
              break
            end
          end
        end
      end
    end
  end
  return blocks
end

local function spec(kind)
  return function(ai_type)
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local regions = {}
    for _, b in ipairs(find_blocks(kind, lines)) do
      local s, e = b[1], b[2]
      if ai_type == 'a' then
        if kind ~= 'block' then
          -- include ''' doc comments and <Attribute> lines directly above
          while s > 1 and (lines[s - 1]:match("^%s*'''") or lines[s - 1]:match('^%s*<')) do
            s = s - 1
          end
        end
        regions[#regions + 1] = {
          from = { line = s, col = 1 },
          to = { line = e, col = math.max(#lines[e], 1) },
        }
      elseif e - s >= 2 then
        regions[#regions + 1] = {
          from = { line = s + 1, col = 1 },
          to = { line = e - 1, col = math.max(#lines[e - 1], 1) },
        }
      end
    end
    return regions
  end
end

function M.config()
  return {
    custom_textobjects = {
      f = spec('member'),
      c = spec('type'),
      o = spec('block'),
    },
  }
end

-- Exposed for testing.
M._find_blocks = find_blocks

return M
