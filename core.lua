require "fcd"

function OperationEntry(arg)
    arg.number     = arg.number     or ""
    arg.rq_op      = arg.rq_op      or " "
    arg.bracket    = arg.bracket    or " "
    arg.calculated = arg.calculated or false
    arg.stub       = arg.stub       or false
    return arg
end
function Context()
    local C = {}
    C.operation_stack        = {}
    C.number_memory          = {}
    C.greyed_out             = false
    C.precision              = 2
    C.fraction_style         = 1
    C.question_mark          = " "
    return C
end

function at(array, index, default)
    if index < 0 then
        index = #array + index + 1
    end
    if type(array) == "table" then
        return array[index] or default
    elseif index <= #array then
        return array:sub(index, index)
    end
    return default
end
function current_operation(C)
    if C.operation_stack[1] == nil then
        C.operation_stack[1] = OperationEntry{}
    end
    return at(C.operation_stack, -1)
end
function previous_operation(C, go_further_back_by)
    return at(C.operation_stack, -2 - (go_further_back_by or 0), OperationEntry{stub = true})
end
function is_current_valid(C)
    local number = current_operation(C).number
    local p_char = at(number, -1)

    if     number:find("^[ABCM]") then
        return true
    elseif p_char == "." or number:find("^-?$") then
        return false
    elseif p_char == "/" and not number:find("[.]") then
        return false
    end
    return true
end
function get_num_mem(C, array, idx)
    local ret = C.number_memory[array]
    if not ret then
        ret = {}
        C.number_memory[array] = ret
    end
    
    if idx then
        return ret[idx] or "0.00000000"
    else
        return ret
    end
end

function to_fraction(decimal_part)
    local function frc(f, i)
        if i == 0 then
            return 1, math.floor(1/f)
        end

        local n, d = frc(1 / f % 1, i - 1)
        n = n + math.floor(1 / f) * d
        return d, n
    end

    local f = tonumber("0." .. decimal_part)
    local p = #decimal_part + 2
    local i = 0

    if f == 0.0 then
        return 0, 1
    end

    repeat
        local n, d = frc(f, i)
        i = i + 1
        if ("%.15f"):format(n/d):sub(3, p) == decimal_part then
            return n, d
        end
    until(i > 15)
    error("to_fraction stuck on 0."..decimal_part)
end
function string_round(arg)
    local C          = arg[1]
    local string     = arg[2].number
    local calculated = arg[2].calculated
    local _, _, ABCM, idx, append = string:find("([ABCM])(%d?)(/?)")

    if ABCM then
        calculated = true
        if idx and idx ~= "" then
            idx = idx + 2
        else
            idx = 1
        end
        string = (get_num_mem(C, ABCM, idx) .. append):gsub("//$", "")
        if arg.remove_pointers then
            arg[2].number = string
            arg[2].calculated = true
        end
    end

    local separator = "/"
    local sign = ""
    if arg.visual then
        separator = " "
        sign = " "
    end

    if string:find("-") then
        string = string:sub(2)
        sign = "-"
    end

    local fraction = table.pack(select(3, string:find("^([^/]*)/?([^/]*)/?([^/]*)")))
    local _, _, whole, decimal_part = fraction[1]:find("^([^.]*)[.]([^.]*)")
    for i = 1, 3 do
        fraction[i] = fraction[i] ~= "" and fraction[i] or nil
    end
    fraction.n = select(2, string:gsub("/", "")) + 1

    local ret_string
    local ret_float

    if decimal_part then
        if whole:find("[^%d]") or whole == "" then
            whole = nil
        end

        if calculated then
            decimal_part = decimal_part:sub(1, C.precision)
        end

        if     fraction.n == 1 then
            ret_string = ("%s.%s"):format(whole or "", decimal_part)
            ret_float = fcd(ret_string)
        elseif fraction.n == 2 then
            if tonumber(whole) == 0 then
                whole = nil
            end
            local n, d
            if fraction[2] then
                n = math.ceil(fraction[2] * ("0."..decimal_part))
                d = fraction[2]
            else
                n, d = to_fraction(decimal_part)
            end
            if C.fraction_style == 2 then
                n = n + (whole or 0) * d
                whole = nil
            end
            if n == 0 then
                ret_string = tostring(whole or "0")
            else
                ret_string = ("%s%s/%s"):format(whole and whole .. separator or "", n, d)
            end
            ret_float = fcd_add(fcd(whole), fcd(n / d))
        end

    elseif fraction.n == 1 then
        ret_string = string
        ret_float  = fcd(fraction[1] or 0)
    elseif fraction.n == 2 then
        ret_string = ("%s/%s"):format(fraction[1] and fraction[1] or "1", fraction[2] or "")
        ret_float  = fcd_div(fcd(fraction[1] or 1), fcd(fraction[2] or 1))
    elseif fraction.n == 3 then
        ret_string = ("%s%s%s/%s"):format(fraction[1] or "1", separator, fraction[2] or "1", fraction[3] or "")
        ret_float  = fcd_add(fcd(fraction[1] or 1), fcd_div(fcd(fraction[2] or 1), fcd(fraction[3] or 1)))
    end

    if arg.to_float then
        return ret_float, sign, fraction.n > 1 and 2 or fcd_is_int(ret_float) and 1 or 0
    else
        return sign .. ret_string
    end
end
function insert_number_memory(C, equals, bracket, number)
    local selected_array = (not equals and "C") or (bracket == "(" and "B") or "A"

    if get_num_mem(C, selected_array)[1] ~= number then
        if not (C.greyed_out and C.greyed_out > 1) then
            C.override_previous_memory = false
        end

        if C.override_previous_memory then
            get_num_mem(C, selected_array)[1] = number
        else
            table.insert(get_num_mem(C, selected_array), 1, number)
            get_num_mem(C, selected_array)[12] = nil
        end
        
        if C.greyed_out and C.greyed_out > 1 then
            C.override_previous_memory = true
        end
    end
end

function calculate(arg)
    local C = arg[1]
    local curr = current_operation(C)
    local prev = previous_operation(C)

    if prev.rq_op == " " and not prev.stub then
        local idx = (tonumber(curr.number:sub(2)) or -1) + 2
        C.operation_stack[#C.operation_stack] = nil
        local result = calculate(arg)
    
        if not arg.return_result then
            get_num_mem(C, "M")[idx] = result.number
        else
            C.operation_stack[#C.operation_stack + 1] = curr
        end
    
        return result
    end

    local a, a_sign, a_frc = string_round{C, prev, to_float=true}
    local op = prev.rq_op
    local b, b_sign, b_frc = string_round{C, curr, to_float=true, remove_pointers=arg.remove_pointers}

    if prev.stub or prev.bracket == "(" then
        if arg.equals then
            if curr.rq_op == " " then
                curr.number = b_sign..fcd_to_string(b)
                curr.calculated = true
                insert_number_memory(C, arg.equals, prev.bracket, curr.number .. (b_frc >= 2 and "/" or ""))
                return curr

            else
                C.question_mark = "?"
                return nil
            end
        end
        return nil
    end

    local frc = a_frc + b_frc > 2 and "/" or ""
    local result = fcd_ZERO
    local r_sign = a_sign

    if     op == "+" or op == "−" then
        if b_sign ~= a_sign then
            op = op == "+" and "−" or "+"
        end

        if op == "+" then
            result = fcd_add(a, b)
        else
            if fcd_cmp(a, b) < 0 then
                result = fcd_sub(b, a)
                r_sign = a_sign == "-" and "" or "-"
            else
                result = fcd_sub(a, b)
            end
        end
    elseif op == "×" then
        result = fcd_mul(a, b)
        r_sign = a_sign ~= b_sign and "-" or ""
    elseif op == "^" then
        frc = ""

        local t = {fcd_to_string(b):find("^([^.]*)[.]([^.]*)")}
        local _, _, w, f = fcd_to_string(b):find("^([^.]*)[.]([^.]*)")
        local n, d = to_fraction(f)
        n = n + (w ~= "" and w * d or 0)
        result = fcd_root(a, fcd(d))
        result = fcd_pow(result, fcd(n))

        if b_sign == "-" then
            result = fcd_div(fcd_ONE, result)
        end
    elseif op == "÷" or op == "\\" then
        if op == "\\" then
            a, b = b, a
        end

        result = fcd_div(a, b)
        r_sign = a_sign ~= b_sign and "-" or ""
    end

    if fcd_cmp(result, fcd_ZERO) == 0 then
        r_sign = ""
    end

    result = fcd_add(result, fcd(".0000000005")) -- on tenth decimal place to not interfere with frc

    if arg.return_result then
        prev = OperationEntry{}
    end
    prev.number = r_sign..fcd_to_string(result)..frc
    prev.calculated = true

    if not arg.return_result then
        insert_number_memory(C, arg.equals, previous_operation(C, 1).bracket, prev.number)
    end

    if not C.greyed_out then
        prev.rq_op   = curr.rq_op
        prev.bracket = curr.bracket
        if not arg.return_result then
            C.operation_stack[#C.operation_stack] = nil
        end
    end

    return prev
end
function update_display(C, is_test)
    if C.Full_clear_on_button_press then
        return
    end

    local prev3 = previous_operation(C, 2)
    local prev2 = previous_operation(C, 1)
    local prev  = previous_operation(C)
    local curr  = current_operation(C)
    local calc  = calculate{C, return_result=true}

    local line_2 = "NOT ASSIGNED!"
    local line_1 = "NOT ASSIGNED!"

    if curr.rq_op ~= " " or curr.bracket == "(" then
        if calc then
            line_1 = ("%s%s%-26s"):format(prev2.rq_op, prev2.bracket, string_round{C, calc, visual=true})
        else
            line_1 = ("%s%s%-26s"):format(prev.rq_op, prev.bracket, string_round{C, curr, visual=true})
        end
        line_2 = curr.rq_op .. curr.bracket.."                              "
    else
        local memory_location = "    "
        if at(curr.number, 1, ""):find("^[ABCM]") then
            memory_location = ("[%-2s]"):format(curr.number:gsub("/", ""))
        end

        if prev.rq_op ~= " " or prev.stub then
            line_2 = ("%s%s%-26s"):format(prev.rq_op, prev.bracket, string_round{C, curr, visual=true})
            if C.immediate and calc then
                line_1 = line_2
                line_2 = (" =%-26s"):format(string_round{C, calc, visual=true})
            else
                line_1 = ("%s%s%-26s"):format(prev2.rq_op, prev2.bracket, string_round{C, prev, visual=true})
            end
        else
            memory_location = (">%-2s<"):format(curr.number:gsub("/", ""))
            line_2 = (" >%-26s"):format(string_round{C, curr, visual=true})
            if calc then
                line_1 = ("%s%s%-26s"):format(prev3.rq_op, prev3.bracket, string_round{C, calc, visual=true})
            else
                line_1 = ("%s%s%-26s"):format(prev2.rq_op, prev2.bracket, string_round{C, prev, visual=true})
            end
        end

        line_2 = line_2 .. memory_location
    end

    line_1 = line_1 .. "  " .. C.question_mark .. " "

    if is_test then
        return line_1 .. "\n" .. line_2
    end

    if C.Display then
        display(C, line_1, C.greyed_out, line_2)
    end
end


function handle_equals_button(C)
    local prev = previous_operation(C)

    if not is_current_valid(C) then
        C.question_mark = "?"
        return
    end
    
    local op_stack_for_greyed_out = prev.rq_op == " " and prev.number ~= "" and 3 or 2
    if #C.operation_stack == op_stack_for_greyed_out and prev.bracket == " " then
        C.greyed_out = (C.greyed_out or 0) + 1
    end

    if calculate{C, equals=true, remove_pointers=true} then
        previous_operation(C).bracket = " "
    end
end
function handle_del_button(C)
    if C.greyed_out then
        C.greyed_out = false
        return
    end

    local curr = current_operation(C)

    if     curr.bracket ~= " " then
        curr.bracket = " "
    elseif curr.rq_op ~= " " then
        curr.rq_op = " "
    else
        if curr.calculated then
            curr.number = string_round{C, curr}
            curr.calculated = false
        end
        curr.number = curr.number:sub(1, -2)

        if curr.number == "" then
            C.operation_stack[#C.operation_stack] = nil
        end
    end
end
function handle_clr_button(C)
    C.operation_stack[#C.operation_stack] = nil
end
function handle_number_button(C, append)
    local curr = current_operation(C)
    append = append:sub(1, 1)

    if     C.greyed_out and append:find("[/M]") then
        curr.rq_op = " "

    elseif curr.rq_op ~= " " then
        calculate{C, remove_pointers=true}
        C.operation_stack[#C.operation_stack + 1] = OperationEntry{}
        curr = current_operation(C)
    end

    if curr.calculated and append ~= "/" then
        curr.number = string_round{C, curr}
        curr.calculated = false
    end

    local f_char = at(curr.number, 1, "")
    local p_char = at(curr.number, -1, "")

    if     append == "/" and p_char == "/" and (f_char:find("[ABCM]") or curr.number:find("[.]")) then
        curr.number = curr.number:sub(1, -2)

    elseif f_char:find("[ABC]") and append ~= "M" or f_char == "M" then
        local last_num_mem = f_char == "M" and 10 or #get_num_mem(C, f_char) - 1

        if     f_char == append then
            local next_id = at(curr.number, 2)
            next_id = (tonumber(next_id) or -1) + 1
            if next_id >= last_num_mem then
                C.question_mark = "?"
                return
            end
            curr.number = f_char .. next_id

        elseif append:find("[ABC]") and f_char ~= "M" then
            curr.number = append
        elseif append:find("%d") then
            if tonumber(append) >= last_num_mem then
                C.question_mark = "?"
                return
            end
            curr.number = f_char .. append
        elseif append == "/" then
            curr.number = curr.number .. "/"
        else
            C.question_mark = "?"
        end

    elseif append:find("[./]") then
        local count = select(2, curr.number:gsub("[./]", ""))

        if     append == "." and count < 1 then
            curr.number = curr.number .. "."
        elseif append == "/" and count < 2 and p_char ~= "." then
            curr.number = curr.number .. "/"
        else
            C.question_mark = "?"
        end
    elseif p_char == "/" and append == "0" then
        C.question_mark = "?"

    elseif curr.number == "" or append:find("%d") then
        if curr.number:find("%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") then
            C.question_mark = "?"
        else
            curr.number = curr.number .. append
        end
    elseif append == "M" then
        C.operation_stack[#C.operation_stack + 1] = OperationEntry{number = "M"}
    else
        C.question_mark = "?"
    end
end
function handle_operation_button(C, op)
    local curr = current_operation(C)
    local prev = previous_operation(C)

    if     (prev.stub or prev.rq_op ~= " ") and (curr.rq_op == " " and is_current_valid(C)) or C.greyed_out then
        curr.rq_op = op
    elseif op == "−" then
        handle_number_button(C, "-")
    elseif curr.rq_op == op then
        if     op == "×" then
            curr.rq_op = "^"
        elseif op == "÷" then
            curr.rq_op = "\\"
        else
            C.question_mark = "?"
        end
    else
        C.question_mark = "?"
    end
end
function handle_bracket_button(C)
    local curr = current_operation(C)
    local prev = previous_operation(C)

    if curr.rq_op ~= " " then
        curr.bracket = curr.bracket == " " and "(" or " "
    else
        if prev.stub or prev.rq_op == " " then
            C.question_mark = "?"
        else
            prev.bracket = prev.bracket == " " and "(" or " "
        end
    end
end


function handle_button_press(C, text)
    C.question_mark = " "

    if C.Full_clear_on_button_press then
        C.Full_clear_on_button_press = false
        if text == "CLR" then
            update_display(C)
            return
        else
            C.operation_stack = {}
            C.greyed_out      = false
        end
    end

    if     text == "="   then
        handle_equals_button(C)
    elseif text == "DEL" then
        handle_del_button(C)
    else
        local handle_button_fn = ({
            ["CLR"] = handle_clr_button,
            ["0"]   = handle_number_button,
            ["1"]   = handle_number_button,
            ["2"]   = handle_number_button,
            ["3"]   = handle_number_button,
            ["4"]   = handle_number_button,
            ["5"]   = handle_number_button,
            ["6"]   = handle_number_button,
            ["7"]   = handle_number_button,
            ["8"]   = handle_number_button,
            ["9"]   = handle_number_button,
            ["/"]   = handle_number_button,
            ["."]   = handle_number_button,
            ["Ans"] = handle_number_button,
            ["B"]   = handle_number_button,
            ["C"]   = handle_number_button,
            ["M"]   = handle_number_button,
            ["+"]   = handle_operation_button,
            ["−"]   = handle_operation_button,
            ["×"]   = handle_operation_button,
            ["÷"]   = handle_operation_button,
            ["("]   = handle_bracket_button,
        })[text]
        
        if handle_button_fn then
            if C.greyed_out then
                handle_clr_button(C)
            end
            handle_button_fn(C, text)
            C.greyed_out = false
        else
            C.question_mark = "?"
        end
    end

    update_display(C)
end
function switch_precision(C, switch)
    C.precision = ({left=2, none=4, right=8})[switch]
    update_display(C)
end
function switch_fraction(C, switch)
    C.fraction_style = ({left=1, right=2})[switch]
    update_display(C)
end
function switch_immediate(C, switch)
    C.immediate = ({left=false, right=true})[switch]
    update_display(C)
end

function run_tests()
    local test_result = "["
    local function test(in_sequence, output)
        local TC = Context()

        local success, error = pcall(function()
            for i = 1, #in_sequence do
                local key = in_sequence:sub(i, i)
                if     key:find("[!@#$]") then
                    switch_precision(TC, ({["!"]="left", ["@"]="none", ["#"]="right", ["$"]="right"})[key])
                elseif key:find("[%%^]") then
                    switch_fraction(TC, ({["%"]="left", ["^"]="right"})[key])
                elseif key:find("[-Sdc*:A]") then
                    key = ({["-"]="−", ["S"]="Sel", ["d"]="DEL", ["c"]="CLR", ["*"]="×", [":"]="÷", ["A"]="Ans"})[key]
                    handle_button_press(TC, key)
                else
                    handle_button_press(TC, key)
                end
            end
            result = update_display(TC, true)
            if result == output then
                test_result = test_result .. "-"
            else
                test_result = test_result .. "/"
                print("Fail \""..in_sequence.."\":\n"..
                result:gsub("% ", "`")..
                "\nExpected:\n"..
                output:gsub("% ", "`")..
                "\n")
            end
        end)
        if success then
        else
            test_result = test_result .. "!"
            print("Fail \""..in_sequence.."\":\n"..
            error..
            "\nExpected:\n"..
            output:gsub("% ", "`")..
            "\n")
        end
    end

    test("",                "                                \n                                ")
    test("1+23dddd",        "                                \n                                ")
    test("$/6=",            "                                \n   0.16666666                   ")
    test("$/6=/",           "                                \n   1/6                          ")
    test("$1:6=/",          "                                \n   1/6                          ")
    test("%/3=/",           "                                \n   1/3                          ")
    test("/2+0=",           "   1/2                          \n+  0                            ")
    test("/2+1=",           "   1 1/2                        \n+  1                            ")
    test("/2+0=cA/",        "                                \n   0.50                     [A ]")
    test("A5",              "                              ? \n   0.00                     [A ]")
    test("/2=cA",           "                                \n   1/2                      [A ]")
    test(".6900/",          "                                \n   69/100                       ")
    test("$.00000001/=",    "                                \n   0.00000001                   ")
    test("1+(2*",           "+( 2                            \n×                               ")
    test("1:0+",            "   99999999999999.99            \n+                               ")   --test("1:0+",            "   1.00                         \n+                               ")
    test("%2=/",            "                                \n   2                            ")
    test("@1.33//",         "                                \n   1.33                         ")
    test("@1/3=//",         "                                \n   0.3333                       ")
    test("0=/",             "                                \n   0                            ")
    test("A+",              "   0.00                         \n+                               ")
    test("@1:(0.0001=+!",   "   99999999999999.99            \n+                               ")   --test("@1:(0.0001=+!",   "   1.00                         \n+                               ")
    test("A.",              "                              ? \n   0.00                     [A ]")
    test(".01/101",         "                                \n   2/101                        ")
    test("00.1/",           "                                \n   1/10                         ")
    test("1+(2*3+B",        "+( 6.00                         \n+  0.00                     [B ]")
    test("2+2=S",           "   4.00                       ? \n+  2                            ")
    test("^1.2/3",          "                                \n   4/3                          ")
    test("//2",             "                                \n   1 1/2                        ")
    test("///",             "                              ? \n   1 1/                         ")
    test("1+2-3",           "   3.00                         \n−  3                            ")
    test("12*//2=",         "   18                           \n×  1 1/2                        ")
    test("-2-1=",           "  -3.00                         \n−  1                            ")
    test("2*-2=",           "  -4.00                         \n× -2                            ")
    test("$100**100==",     "   99999999999999.99999999      \n^  100                          ")
    test("10**10=",         "   10000000000.00               \n^  10                           ")
    test(".1234567123/",    "                                \n   19589/158671                 ")
    test("$9**.33=",        "   2.06490477                   \n^  .33                          ")
    test("1+1=A=",          "   4.00                         \n+  2.00                         ")
    test("$/6*3/4=",        "   1/8                          \n×  3/4                          ")
    test("B+(2+2=",         "   0.00                         \n+  4.00                         ")
    test("0=c1+0==AA",      "   1.00                         \n+  0.00                     [A0]")
    test("1+1===2===AAAA",  "   10.00                        \n+  2.00                     [A2]")
    test("/3*30=",          "   10                           \n×  30                           ")

    print(test_result .. "]")
end
