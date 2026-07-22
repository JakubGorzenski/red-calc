data:extend{{
    type = "bool-setting",
    name = "red-calc-debug",
    setting_type = "runtime-global",
    default_value = false,
}, {
    type = "string-setting",
    name = "red-calc-keyboard_in",
    setting_type = "runtime-per-user",
    default_value = "When in focus",
    allowed_values = {
        "Never",
        "When in focus",
        "Always",
    }
}}