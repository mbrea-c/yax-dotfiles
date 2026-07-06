local Component = require("nui-components.component")

local Line = require("nui.line")

local fn = require("nui-components.utils.fn")

--- @class nui-components.Paragraph: nui-components.Component
local Paragraph = Component:extend("Paragraph")

local function get_max_width(lines)
  return fn.ireduce(lines, function(acc, line)
    return math.max(acc, line:width())
  end, 0)
end

function Paragraph:init(props, popup_options)
  Paragraph.super.init(
    self,
    fn.merge({
      lines = "",
      align = "left",
      truncate = false,
      max_lines = nil,
      -- LOCAL ADAPTATION (agentic.nvim): when false, left-aligned lines are not
      -- right-padded with trailing spaces to the window width. Default true
      -- preserves upstream behaviour. See _calculate_gap_width.
      fill = true,
    }, props),
    fn.deep_merge({
      buf_options = {
        filetype = props.filetype or "",
      },
      win_options = {
        linebreak = fn.default_to(props.linebreak, true),
      },
    }, popup_options)
  )
end

function Paragraph:prop_types()
  return {
    lines = { "table", "string" },
    align = "string",
    truncate = "boolean",
    max_lines = "number",
    fill = "boolean",
  }
end

function Paragraph:_calculate_gap_width(max_width, text_width)
  local props = self:get_props()
  local align, truncate = props.align, props.truncate

  -- LOCAL ADAPTATION (agentic.nvim): `fill = false` suppresses the right-gap
  -- padding that left-aligned lines otherwise get (padding each line with
  -- trailing spaces out to the window width). That padding is baked into the
  -- buffer text at render time, so it's sized to the width AT RENDER — and
  -- on_update does NOT re-run on a pure window resize. With `wrap` on, a line
  -- still padded to a now-wider width wraps into spurious blank rows when the
  -- window shrinks (the "layout corruption after resize"). We don't need the
  -- fill at all: the transcript's background is painted by winhighlight
  -- (Normal -> AgenticTranscriptBg) across the whole window, not by space
  -- characters. With no padding, line length is width-independent and Neovim's
  -- own `wrap` reflows live on resize — no re-render needed.
  if align == "left" and props.fill == false then
    return 0, 0
  end

  local gap_width = max_width - text_width
  if align == "left" and not truncate then
    return 0, gap_width
  elseif align == "center" then
    return math.floor(gap_width / 2), truncate and 0 or math.ceil(gap_width / 2)
  elseif align == "right" then
    return gap_width, 0
  end

  return 0, 0
end

function Paragraph:_truncate_text(text, max_length)
  if vim.api.nvim_strwidth(text) > max_length then
    return string.sub(text, 1, max_length - 1) .. "…"
  end

  return text
end

function Paragraph:_truncate_line(line, max_width)
  local width = line:width()
  local last_part_idx = #line._texts

  while width > max_width do
    local extra_width = width - max_width
    local last_part = line._texts[last_part_idx]

    if last_part:width() <= extra_width then
      width = width - last_part:width()
      line._texts[last_part_idx] = nil
      last_part_idx = last_part_idx - 1

      if last_part:width() == extra_width then
        last_part = line._texts[last_part_idx]
        last_part:set(self:_truncate_text(last_part:content() .. " ", last_part:width()))
      end
    else
      last_part:set(self:_truncate_text(last_part:content(), last_part:width() - extra_width))
      width = width - extra_width
    end
  end
end

function Paragraph:get_content()
  if not vim.api.nvim_buf_is_valid(self.bufnr) then
    return ""
  end

  local lines = vim.api.nvim_buf_get_lines(self.bufnr, 0, -1, false)
  return table.concat(lines, "\n")
end

function Paragraph:clear()
  self:modify_buffer_content(function()
    vim.api.nvim_buf_set_lines(self.bufnr, 0, -1, false, {})
  end)
end

function Paragraph:get_lines()
  local props = self:get_props()
  local lines = props.lines

  if type(props.lines) == "string" then
    lines = fn.imap(vim.split(lines, "\n"), function(text)
      local line = Line()
      line:append(text)
      return line
    end)
  end

  if props.prepare_lines then
    return props.prepare_lines(lines, self)
  end

  return lines
end

function Paragraph:set_hl_group(lines, hl_group)
  fn.ieach(lines, function(line)
    fn.ieach(line._texts, function(text)
      text.extmark = { hl_group = hl_group }
    end)
  end)
end

function Paragraph:on_layout()
  local lines = self:get_lines()
  local max_width = get_max_width(lines)
  local parent = self:get_parent()
  local direction = parent and parent:get_direction() or "column"
  local is_row_direction = direction == "row"
  local props = self:get_props()

  local height = math.max(1, #lines)

  if props.max_lines then
    height = math.min(props.max_lines, height)
  end

  return {
    width = is_row_direction and math.max(1, max_width) or nil,
    height = is_row_direction and nil or height,
  }
end

-- LOCAL ADAPTATION (agentic.nvim): a stable string fingerprint of a NuiLine
-- capturing both its text and its highlighting, used by the minimal-update
-- diff in on_update so a highlight-only change still forces a re-render. Each
-- segment contributes its content + hl_group + hl_eol (the extmark fields we
-- vary); cheap to build and compare.
function Paragraph:_line_signature(line)
  local parts = {}
  for _, text in ipairs(line._texts or {}) do
    local ex = text.extmark or {}
    parts[#parts + 1] = text:content() .. "\1" .. tostring(ex.hl_group) .. "\1" .. tostring(ex.hl_eol)
  end
  return table.concat(parts, "\2")
end

function Paragraph:on_update()
  self:modify_buffer_content(function()
    local renderer = self:get_renderer()
    local lines = self:get_lines()
    local size = self:get_size()
    local props = self:get_props()
    local border_delta_size = self:get_border_delta_size()

    if not self:is_hidden() then
      self._private.last_width = size.width
    end

    local width = (self._private.last_width or size.width) - border_delta_size.width

    -- LOCAL ADAPTATION (agentic.nvim): MINIMAL UPDATE. Only rewrite a line when
    -- it actually changed since the last render. Upstream unconditionally
    -- `nvim_buf_set_lines`-rewrote EVERY line every render; during streaming
    -- (a render every ~40ms) that churned the whole buffer constantly —
    -- corrupting any extmarks we (or features like markdown highlighting) place
    -- on stable lines, and adding flicker. Skipping unchanged lines leaves their
    -- text AND extmarks intact.
    --
    -- "Changed" is decided by a per-line SIGNATURE (content + each segment's
    -- highlight), compared against the previous render's signatures cached on
    -- the component. This catches highlight-only changes too (same text, new
    -- colour — e.g. a tool-call status recolour), so no stale highlight survives.
    -- See modules/.../agentic/default.nix note on vendored nui-components patches.
    local prev_sigs = self._private.line_signatures or {}
    local new_sigs = {}

    fn.ieach(lines, function(line, index)
      local new_line = Line()

      local left_gap_width, right_gap_width = self:_calculate_gap_width(width, line:width())

      if left_gap_width > 0 then
        new_line:append(string.rep(" ", left_gap_width))
      end

      if props.truncate then
        self:_truncate_line(line, width)
      end

      new_line:append(line)

      if right_gap_width > 0 then
        new_line:append(string.rep(" ", right_gap_width))
      end

      local sig = self:_line_signature(new_line)
      new_sigs[index] = sig

      -- Re-render only when this row's content or highlighting changed.
      if prev_sigs[index] ~= sig then
        new_line:render(self.bufnr, -1, index)
      end
    end)

    self._private.line_signatures = new_sigs

    -- LOCAL ADAPTATION (agentic.nvim): truncate the buffer to the new line
    -- count. Line:render writes each line by index but never shrinks the buffer,
    -- so a render with fewer lines than the previous one left stale trailing
    -- lines (e.g. collapsing a tool call, hiding thoughts). Upstream callers
    -- worked around this by padding lines to the window height (prepare_lines);
    -- trimming here fixes it at the source so that padding is unnecessary.
    -- See modules/.../agentic/default.nix note on vendored nui-components patches.
    if vim.api.nvim_buf_is_valid(self.bufnr) then
      vim.api.nvim_buf_set_lines(self.bufnr, #lines, -1, false, {})
    end

    if #lines > 0 then
      vim.schedule(function()
        renderer:redraw()
      end)
    end
  end)
end

return Paragraph
