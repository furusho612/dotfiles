-- Ghostty の keybind = shift+enter=text:\n を移行する
rex.bind("shift+enter", "pane.send_key", { key = "ctrl+j" })

-- ペイン操作のショートカット。cmd+r と cmd+d は Rex のデフォルトを上書きする
rex.bind("cmd+r", "pane.split.right")
rex.bind("cmd+l", "pane.split.left")
rex.bind("cmd+d", "pane.split.down")
rex.bind("cmd+u", "pane.split.up")
rex.bind("cmd+z", "pane.zoom")
rex.bind("cmd+x", "pane.close")

-- ペインのリサイズ。Vim の方向キーに合わせて divider を動かす。amount は省略時 5
rex.bind("ctrl+cmd+h", "pane.resize", { direction = "left" })
rex.bind("ctrl+cmd+j", "pane.resize", { direction = "down" })
rex.bind("ctrl+cmd+k", "pane.resize", { direction = "up" })
rex.bind("ctrl+cmd+l", "pane.resize", { direction = "right" })
