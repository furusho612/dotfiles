-- 各タブで動くエージェントの状態をフロートペインに描画する。
-- `rex do agent-status.lua` で実行し、1 秒ごとに再描画する。
-- `rex do agent-status.lua once=true` を渡すと 1 回だけ描画して終了する。

local TERMINAL = "com.superlogical.terminal"
local INTERVAL = 1

-- 状態を報告しないエージェントも、前景のプログラム名で拾う
local AGENT_NAMES = {
  ["claude"] = true,
  ["claude-code"] = true,
  ["opencode"] = true,
  ["codex"] = true,
  ["copilot"] = true,
  ["gemini"] = true,
  ["crush"] = true,
  ["vibe"] = true,
  ["pi"] = true,
  ["cursor-agent"] = true,
  ["aider"] = true,
  ["goose"] = true,
}

local STATE_COLORS = {
  idle = "2",
  working = "33",
  blocked = "1;31",
  done = "32",
  error = "31",
  running = "36",
}

-- 複数のレコードがあるとき、最も対応が必要な状態を選ぶ
local STATE_PRIORITY = {
  blocked = 5,
  error = 4,
  working = 3,
  done = 2,
  idle = 1,
}

local SPINNER = { "|", "/", "-", "\\" }

local WIDE_RANGES = {
  { 0x1100, 0x115F },
  { 0x2E80, 0x303E },
  { 0x3041, 0x33FF },
  { 0x3400, 0x4DBF },
  { 0x4E00, 0x9FFF },
  { 0xA000, 0xA4CF },
  { 0xAC00, 0xD7A3 },
  { 0xF900, 0xFAFF },
  { 0xFE30, 0xFE4F },
  { 0xFF00, 0xFF60 },
  { 0xFFE0, 0xFFE6 },
  { 0x1F300, 0x1FAFF },
  { 0x20000, 0x3FFFD },
}

-- UTF-8 の文字をコードポイント単位に分ける。端末の桁数を数えるために使う
local function decode_utf8(text)
  local chars = {}
  local i = 1
  while i <= #text do
    local first = text:byte(i)
    local length, code
    if first < 0x80 then
      length, code = 1, first
    elseif first < 0xE0 then
      length, code = 2, first % 0x20
    elseif first < 0xF0 then
      length, code = 3, first % 0x10
    else
      length, code = 4, first % 0x08
    end
    for j = 1, length - 1 do
      local byte = text:byte(i + j)
      if not byte then
        length = j
        break
      end
      code = code * 0x40 + (byte % 0x40)
    end
    chars[#chars + 1] = { code = code, start = i, length = length }
    i = i + length
  end
  return chars
end

local function char_width(code)
  if code >= 0x300 and code <= 0x36F then
    return 0
  end
  for _, range in ipairs(WIDE_RANGES) do
    if code >= range[1] and code <= range[2] then
      return 2
    end
  end
  return 1
end

local function display_width(text)
  local width = 0
  for _, char in ipairs(decode_utf8(text)) do
    width = width + char_width(char.code)
  end
  return width
end

local function truncate(text, limit)
  if display_width(text) <= limit then
    return text
  end
  local ellipsis = "..."
  local budget = limit - #ellipsis
  local parts = {}
  local width = 0
  for _, char in ipairs(decode_utf8(text)) do
    local char_digits = char_width(char.code)
    if width + char_digits > budget then
      break
    end
    parts[#parts + 1] = text:sub(char.start, char.start + char.length - 1)
    width = width + char_digits
  end
  return table.concat(parts) .. ellipsis
end

local function pad(text, limit)
  local width = display_width(text)
  if width >= limit then
    return text
  end
  return text .. string.rep(" ", limit - width)
end

local function color(code, text)
  return "\27[" .. code .. "m" .. text .. "\27[0m"
end

local function shorten_home(path)
  if not path then
    return ""
  end
  local home = os.getenv("HOME")
  if home and home ~= "" and path:sub(1, #home) == home then
    local boundary = path:sub(#home + 1, #home + 1)
    if boundary == "/" or boundary == "" then
      return "~" .. path:sub(#home + 1)
    end
  end
  return path
end

local function terminal_columns()
  if rex.block_id then
    local size = rex.block.call(TERMINAL, "size", {
      session_id = rex.session_id,
      block_id = rex.block_id,
    })
    if size and size.columns and size.columns > 10 then
      return size.columns - 1
    end
  end
  return 99
end

local function call_block(method, session_id, block_id)
  return rex.block.call(TERMINAL, method, {
    session_id = session_id,
    block_id = block_id,
  })
end

-- レコードのうち、最も優先度の高いものを選ぶ。同点なら先頭 (ルート) を採る
local function pick_record(status)
  local best, best_priority
  for _, record in ipairs(status and status.records or {}) do
    local priority = STATE_PRIORITY[record.state] or 0
    if not best or priority > best_priority then
      best, best_priority = record, priority
    end
  end
  return best
end

local function describe_row(window, block)
  local process = call_block("process", rex.session_id, block.block_id)
  local status = call_block("program_status", rex.session_id, block.block_id)
  local record = pick_record(status)
  local foreground = process and process.foreground
  local process_name = foreground and foreground.name
  local app = record and (record.effective_app or record.app)
  local agent = app or process_name
  local known = (process_name and AGENT_NAMES[process_name]) or (app and AGENT_NAMES[app])
  if not known and not (record and record.state and record.state ~= "idle") then
    return nil
  end
  local state = (record and record.state) or "running"
  local detail = record and (record.msg or record.title)
  if not detail or detail == "" then
    detail = shorten_home(foreground and foreground.cwd)
  end
  if record and record.kind then
    detail = "[" .. record.kind .. "] " .. detail
  end
  if record and record.progress then
    detail = record.progress .. "% " .. detail
  end
  return {
    tab = (window.label ~= "" and window.label) or "tab",
    pane = (block.label ~= "shell" and block.label) or nil,
    agent = agent or "?",
    state = state,
    detail = detail,
  }
end

-- 現在のセッションのタブとペインを順にたどり、エージェントの行を集める。
-- 別セッションの view はこのスクリプトの接続に紐づかないため見られない
local function collect_groups()
  local view = rex.session.view{}
  if not view then
    return {}
  end
  local rows = {}
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == TERMINAL then
          local row = describe_row(window, block)
          if row then
            rows[#rows + 1] = row
          end
        end
      end
    end
  end
  if #rows == 0 then
    return {}
  end
  return { { label = view.label, rows = rows } }
end

local function build_lines(columns)
  local groups = collect_groups()
  local counts = { working = 0, blocked = 0, running = 0, done = 0, error = 0 }
  local state_width, agent_width = 0, 0
  for _, group in ipairs(groups) do
    for _, row in ipairs(group.rows) do
      if counts[row.state] then
        counts[row.state] = counts[row.state] + 1
      end
      local state_text = row.state
      state_width = math.max(state_width, #state_text)
      agent_width = math.min(math.max(agent_width, display_width(row.agent)), 16)
    end
  end
  state_width = math.max(state_width, 7) + 2
  agent_width = math.max(agent_width, 6)

  local summary = {}
  for _, state in ipairs({ "working", "blocked", "running", "done", "error" }) do
    if counts[state] > 0 then
      summary[#summary + 1] = state .. " " .. counts[state]
    end
  end
  local status_text = "no agents"
  if #summary > 0 then
    status_text = table.concat(summary, "  ")
  elseif #groups > 0 then
    status_text = "idle"
  end

  local lines = {}
  local header
  if columns >= 60 then
    header = " " .. color("1", "AGENT STATUS") .. "  " .. status_text ..
      "  " .. os.date("%H:%M:%S") .. "  " .. color("2", "ctrl-c to stop")
  elseif columns >= 40 then
    header = " " .. color("1", "AGENT STATUS") .. "  " .. status_text ..
      "  " .. os.date("%H:%M:%S")
  else
    header = " " .. color("1", "AGENT STATUS") .. "  " .. os.date("%H:%M:%S")
  end
  lines[#lines + 1] = header

  if #groups == 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = color("2", " No agent processes found.")
    return lines
  end

  local spin = SPINNER[(os.time() % #SPINNER) + 1]
  for _, group in ipairs(groups) do
    lines[#lines + 1] = ""
    lines[#lines + 1] = " " .. color("1", group.label)
    for _, row in ipairs(group.rows) do
      local marker = row.state == "working" and spin or " "
      local state_text = pad(marker .. " " .. row.state, state_width)
      local state_cell = color(STATE_COLORS[row.state] or "0", state_text)
      local agent_cell = pad(truncate(row.agent, 16), agent_width)
      local location = row.tab
      if row.pane then
        location = location .. " / " .. row.pane
      end
      local rest_width = columns - 2 - state_width - 2 - agent_width - 2
      local rest = ""
      if rest_width >= 10 then
        rest = truncate(location .. "  " .. row.detail, rest_width)
      end
      local line = "  " .. state_cell .. "  " .. agent_cell
      if rest ~= "" then
        line = line .. "  " .. rest
      end
      lines[#lines + 1] = line
    end
  end
  return lines
end

local once = rex.args.once == true

local function render()
  local columns = terminal_columns()
  local lines = build_lines(columns)
  if once then
    for _, line in ipairs(lines) do
      io.write(line, "\n")
    end
    io.flush()
    return
  end
  io.write("\27[H")
  for _, line in ipairs(lines) do
    io.write(line, "\27[K\r\n")
  end
  io.write("\27[J")
  io.flush()
end

render()
if not once then
  rex.every(INTERVAL, render)
end
