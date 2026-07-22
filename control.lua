function print(str)
    game.players[1].print(str)
end

function get_player_context(p_id)
    local C = storage[p_id]
    if C then
        return C
    else
        storage[p_id] = Context()
        return get_player_context(p_id)
    end
end

function display(C, line_1, greyed_out, line_2)
    C.Display:clear()

    local l1_style = C.Display.add{type="label", caption=line_1, style="red-calc-display"}.style
    local l2_style = C.Display.add{type="label", caption=line_2, style="red-calc-display"}.style
    if C.greyed_out then
        if C.immediate then
            l1_style.font_color = {1, 1, 1, 0.5}
        else
            l2_style.font_color = {1, 1, 1, 0.5}
        end
    end
end

require "core"

function create_red_calc(player_index, scale)
    local C = get_player_context(player_index)
    local p = game.players[player_index]
    local s = p.gui.screen
    local temp

    p.set_shortcut_toggled("red-calc-toggle", false)
    if s.red_calc then
        s.red_calc.destroy()
    end

    local rc = s.add{type="frame", name="red_calc", direction="vertical"}
        rc.visible = false
        --  top bar
        local tb = rc.add{type="flow", style="frame_header_flow"}
        tb.style.horizontal_spacing=8
        tb.drag_target=rc

            tb.add{type="label", caption="Red Calculator", style="frame_title", ignored_by_interaction=true}

            temp = tb.add{type="empty-widget", style="draggable_space_header", ignored_by_interaction=true}
            temp.style.height = 24
            temp.style.horizontally_stretchable = true
            temp.style.right_margin = 4

            tb.add{type="sprite-button", name="!close", sprite="utility.close", style="close_button"}

        temp = rc.add{type="frame", name="dp_frame", style="inside_shallow_frame_with_padding"}
            temp.style.padding = {0, 0, 0, 0}

        temp = temp.add{type="flow", name="dp_flow", direction="horizontal"}
            temp.style.padding = {5, 0, 5, 0}
            temp.style.vertical_align = "center"
            temp.style.minimal_height = 45

        -- display
        C.Display = temp.add{type="flow", name="display", direction="vertical"}
            C.Display.style.vertical_spacing = 0
            C.Display.style.horizontal_align = "center"
            C.Display.style.horizontally_stretchable = true

        -- switch bar
        local sb = rc.add{type="flow"}
        sb.style.horizontal_spacing = 16
        
            sb.add{type="switch", name="!prec", allow_none_state=true,
                tooltip={"red-calc.tt_precision"},
                left_label_caption="2",
                right_label_caption="8"}
            sb.add{type="switch", name="!frac",
                tooltip={"red-calc.tt_fraction"},
                left_label_caption="1/2",
                right_label_caption="3/2"}

            --C.Keyboard = "none"
            sb.add{type="switch", name="!immediate",
                tooltip={"red-calc.tt_immediate"},
                left_label_caption="S",
                right_label_caption="I"}

        --  button space
        local bs = rc.add{type="table", column_count=6}
            bs.style.horizontal_spacing = 0
            bs.style.vertical_spacing = 0
            local button_captions = {
                 "M" , "7" , "8" , "9" ,"DEL","CLR",
                 "C" , "4" , "5" , "6" , "×" , "÷" ,
                 "B" , "1" , "2" , "3" , "+" , "−" ,
                "Ans", "/" , "0" , "." , "(" , "=" ,
            }
            local button_colors = {
                "b", "d","d","d", "r","R",
                "b", "d","d","d", "g","g",
                "b", "d","d","d", "g","g",
                "b", "d","d","d", "g","g",
            }
            for i,v in ipairs(button_captions) do
                temp = bs.add{type="button", name="!"..v}
                temp.caption = v

                local col = button_colors[i]

                if     col == "d" then
                    temp.style = "red-calc_number_button"
                elseif col == "r" then
                    temp.style = "tool_button_red"
                elseif col == "R" then
                    temp.style = "red_button"
                elseif col == "g" then
                    temp.style = "red-calc_green_button"
                    temp.style.font = "red-calc-mono"
                elseif col == "b" then
                    temp.style = "red-calc_blue_button"
                end

                temp.style.margin = 1
                temp.style.padding = 0
                temp.style.width = 40 * scale
                temp.style.height = 30 * scale
                --temp.style.font = "default-bold"
            end
end

function toggle_red_calc(player_index)
    local p = game.players[player_index]
    local s = p.gui.screen
    local C = get_player_context(player_index)

    local state = not p.is_shortcut_toggled("red-calc-toggle")
    p.set_shortcut_toggled("red-calc-toggle", state)

    if state then
        C.Display:clear()
        C.Full_clear_on_button_press = true
        C.Focus = true
    else
        C.Focus = "invisible"
        if settings.global["red-calc-debug"].value then
            game.reload_mods()
            create_red_calc(player_index, 1.1)
            --print(fcd_to_string(fcd_root(fcd("98999999999999"), fcd("3"))))
            run_tests()
        end
    end

    s.red_calc.visible = state
end

function press_button(player_index, key, element)
    if key == "close" then
        toggle_red_calc(player_index)
        return
    end

    local C = get_player_context(player_index)

    if key == "prec" then
        switch_precision(C, element.switch_state)
    elseif key == "frac" then
        switch_fraction(C, element.switch_state)
    elseif key == "immediate" then
        switch_immediate(C, element.switch_state)
    else
        handle_button_press(C, key)
    end
end

function pcall_press_button(is_keyboard_input, player_index, key, element)
    local success, error = pcall(press_button, player_index, key, element)
    if not success then
        game.players[player_index].print(error)
    end
end

function gui_handler(event)
    local element = event.element

    if element.get_mod() == "red-calc" then
        local C = get_player_context(event.player_index)
        C.Focus_tick = event.tick
        C.Focus = true
    else
        return
    end

    if element.name:sub(1,1) ~= "!" then
        return
    end

    pcall_press_button(false, event.player_index, element.name:sub(2), element)
end

script.on_event(defines.events.on_player_created, function(event)
    create_red_calc(event.player_index, 1.1)
end)
script.on_configuration_changed(function(config_change_data)
    if config_change_data.mod_changes["red-calc"] then
        for p_id, _ in pairs(game.players) do
            create_red_calc(p_id, 1.1)
        end
    end
end)

script.on_event(defines.events.on_lua_shortcut, function(event)
    if event.prototype_name == "red-calc-toggle" then
        toggle_red_calc(event.player_index)
    end
end)
script.on_event("red-calc-toggle", function(event)
    toggle_red_calc(event.player_index)
end)
script.on_event({"red-calc-unfocus-1", "red-calc-unfocus-2"}, function(event)
    local C = get_player_context(event.player_index)
    if (C.Focus_tick or 0) ~= event.tick then
        C.Focus = false
    end
end)

iname_name_sequence_map = require "button_bindings"
for i, v in pairs(iname_name_sequence_map) do
    script.on_event("red-calc-"..v[2], function(event)
        local C = get_player_context(event.player_index)
        local keyboard = settings.get_player_settings(event.player_index)["red-calc-keyboard_in"].value

        if     C.Focus == "invisible" then
            return
        elseif keyboard == "Always" or (keyboard == "When in focus" and C.Focus) then
            pcall_press_button(true, event.player_index, v[1])
        end
    end)
end

script.on_event(defines.events.on_gui_click, gui_handler)
script.on_event(defines.events.on_gui_switch_state_changed, gui_handler)