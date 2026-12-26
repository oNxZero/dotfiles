local ok, pc = pcall(require, "pc")
if not ok then pc = {} end
local vars = require("variables")

hl.config({
    input = {
        kb_layout          = (pc.keyboard or {}).layout or "us",
        kb_variant         = (pc.keyboard or {}).variant or "",
        kb_model           = (pc.keyboard or {}).model or "",
        numlock_by_default = false,
        repeat_delay       = 600,
        repeat_rate        = 25,
        focus_on_close     = 1,

        touchpad           = {
            natural_scroll       = true,
            disable_while_typing = vars.touchpadDisableTyping,
            scroll_factor        = vars.touchpadScrollFactor,
        },
    },

    binds = {
        scroll_event_delay = 0,
    },

    cursor = {
        hotspot_padding = 1,
    },
})
