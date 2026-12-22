-- Ghostty の keybind = shift+enter=text:\n を移行する
rex.bind("shift+enter", "pane.send_key", { key = "ctrl+j" })

-- ペイン操作のショートカット。cmd+r と cmd+d は Rex のデフォルトを上書きする
rex.bind("cmd+r", "pane.split.right")
rex.bind("cmd+l", "pane.split.left")
rex.bind("cmd+d", "pane.split.down")
rex.bind("cmd+u", "pane.split.up")
rex.bind("cmd+z", "pane.zoom")
rex.bind("cmd+x", "pane.close")

-- ペイン間のフォーカス移動。Vim の方向キーに合わせる。wrap の既定値は true なので明示的に切る
rex.bind("ctrl+alt+h", "pane.focus", { direction = "left", wrap = false })
rex.bind("ctrl+alt+j", "pane.focus", { direction = "down", wrap = false })
rex.bind("ctrl+alt+k", "pane.focus", { direction = "up", wrap = false })
rex.bind("ctrl+alt+l", "pane.focus", { direction = "right", wrap = false })

-- ペインのリサイズ。Vim の方向キーに合わせて divider を動かす。amount は省略時 5
rex.bind("ctrl+cmd+h", "pane.resize", { direction = "left" })
rex.bind("ctrl+cmd+j", "pane.resize", { direction = "down" })
rex.bind("ctrl+cmd+k", "pane.resize", { direction = "up" })
rex.bind("ctrl+cmd+l", "pane.resize", { direction = "right" })

-- 各タブのエージェントの状態をフロートペインに表示する。同じキーで開閉する
rex.action{
  name = "agent_status",
  title = "Agent Status",
  description = "各タブで動くエージェントの状態をフロートペインに表示する",
  run = function(ctx)
    local view, err = rex.session.view{ session_id = ctx.session_id }
    if not view then
      error(err, 0)
    end

    -- 起点のペインがあるタブに表示する。見つからなければアクティブなタブ
    local window_id = view.active_window_id
    for _, window in ipairs(view.windows or {}) do
      for _, layer in ipairs(window.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          if block.block_id == ctx.block_id then
            window_id = window.window_id
          end
        end
      end
    end

    -- 表示済みならそのレイヤーを閉じる
    for _, window in ipairs(view.windows or {}) do
      if window.window_id == window_id then
        for _, layer in ipairs(window.layers or {}) do
          if layer.kind == "floating" then
            for _, block in ipairs(layer.blocks or {}) do
              if block.label == "agent-status" then
                rex.session.close_layer{ session_id = ctx.session_id, layer_id = layer.layer_id }
                return
              end
            end
          end
        end
      end
    end

    local created, create_err = rex.session.new_layer{
      session_id = ctx.session_id,
      window_id = window_id,
      bounds = { x = 0.06, y = 0.06, w = 0.88, h = 0.76 },
      focus = true,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        label = "agent-status",
        options = {
          command = { "rex", "do", os.getenv("HOME") .. "/.config/rex/agent-status.lua" },
          exit = { on_completion = false },
        },
      },
    }
    if not created then
      error(create_err, 0)
    end
  end,
}
rex.bind("cmd+shift+a", "agent_status")
