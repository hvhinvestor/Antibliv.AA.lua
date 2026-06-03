local SCRIPT_NAME = "antibliv.aa"
local SCRIPT_BUILD = "release"
local CONFIG_DB_KEY = "antibliv_aa_configs"
local CONFIG_SELECTED_DB_KEY = "antibliv_aa_selected"
local LEGACY_CONFIG_DB_KEY = "cool_aa_builder_configs"
local LEGACY_SELECTED_DB_KEY = "cool_aa_builder_selected"

local conditions = {
    "Global",
    "Standing",
    "Moving",
    "Slowwalking",
    "Ducking",
    "Crouching Air",
    "Air",
    "On Key"
}

local yaw_modes = { "Backward", "Left", "Right", "At Target" }
local yaw_bases = { "Local View", "At Target" }
local yaw_modifiers = { "Disabled", "Center", "Offset", "Random", "3-Way", "5-Way", "X-Way" }
local native_modifiers = {
    Disabled = true,
    Center = true,
    Offset = true,
    Random = true,
    ["3-Way"] = true,
    ["5-Way"] = true
}
local pitch_modes = { "Default", "Down", "Up", "Zero", "Minimal", "Random" }
local body_freestand = { "Off", "Default", "Reversed" }
local defensive_pitch = { "Default", "Zero", "Up", "Down", "Random" }
local defensive_yaw = { "Default", "Sideways", "Forward", "Backward", "Spin", "Random" }
local defensive_states = { "Standing", "Moving", "Slowwalking", "Ducking", "Crouching Air", "Air" }

local body_freestand_map = {
    Off = "Off",
    Default = "Peek Fake",
    Reversed = "Peek Real"
}

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function normalize_yaw(yaw)
    while yaw > 180 do yaw = yaw - 360 end
    while yaw < -180 do yaw = yaw + 360 end
    return yaw
end

local function keyify(name)
    return (name:gsub("%s+", ""))
end

local function trim(text)
    return tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function notify(msg)
    print(("nl [%s] %s"):format(SCRIPT_NAME, msg))
end

local function contains(list, value)
    for i = 1, #list do
        if list[i] == value then return true end
    end
    return false
end

local base64 = {}

do
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/="

    base64.encode = function(text)
        local encoded = (text:gsub(".", function(char)
            local bits = ""
            local byte = char:byte()

            for shift = 8, 1, -1 do
                bits = bits .. (byte % 2 ^ shift - byte % 2 ^ (shift - 1) > 0 and "1" or "0")
            end

            return bits
        end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(bits)
            if #bits < 6 then return "" end

            local value = 0

            for i = 1, 6 do
                value = value + (bits:sub(i, i) == "1" and 2 ^ (6 - i) or 0)
            end

            return alphabet:sub(value + 1, value + 1)
        end)

        return encoded .. ({ "", "==", "=" })[#text % 3 + 1]
    end

    base64.decode = function(text)
        return (string.gsub(text, "[^" .. alphabet .. "=]", ""):gsub(".", function(char)
            if char == "=" then return "" end

            local bits = ""
            local value = alphabet:find(char, 1, true) - 1

            for shift = 6, 1, -1 do
                bits = bits .. (value % 2 ^ shift - value % 2 ^ (shift - 1) > 0 and "1" or "0")
            end

            return bits
        end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(bits)
            if #bits ~= 8 then return "" end

            local value = 0

            for i = 1, 8 do
                value = value + (bits:sub(i, i) == "1" and 2 ^ (8 - i) or 0)
            end

            return string.char(value)
        end))
    end
end

local cipher = {}

function cipher:base(char)
    return char:lower() == char and ("a"):byte() or ("A"):byte()
end

function cipher:run(text, shift)
    return (text:gsub("%a", function(char)
        local base = self:base(char)
        return string.char((char:byte() - base + shift) % 26 + base)
    end))
end

function cipher:undo(text, shift)
    return self:run(text, -shift)
end

local function current_username()
    local ok, username = pcall(function()
        if common and common.get_username then
            return common.get_username()
        end
    end)

    if ok and type(username) == "string" and username ~= "" then
        return username
    end

    return "unknown"
end

local function safe_find(...)
    local ref = ui.find(...)

    if ref == nil then
        error(("[%s] missing ui ref: %s"):format(SCRIPT_NAME, table.concat({ ... }, " -> ")))
    end

    return ref
end

local refs = {
    yaw = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw"),
    yaw_base = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw", "Base"),
    yaw_offset = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw", "Offset"),
    yaw_modifier = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw Modifier"),
    yaw_modifier_offset = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw Modifier", "Offset"),
    body_yaw = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw"),
    body_inverter = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw", "Inverter"),
    body_options = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw", "Options"),
    body_left_limit = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw", "Left Limit"),
    body_right_limit = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw", "Right Limit"),
    body_freestand = safe_find("Aimbot", "Anti Aim", "Angles", "Body Yaw", "Freestanding"),
    hidden_yaw = safe_find("Aimbot", "Anti Aim", "Angles", "Yaw", "Hidden"),
    pitch = safe_find("Aimbot", "Anti Aim", "Angles", "Pitch"),
    fake_duck = safe_find("Aimbot", "Anti Aim", "Misc", "Fake Duck"),
    slow_walk = safe_find("Aimbot", "Anti Aim", "Misc", "Slow Walk")
}

local menu = {}
menu.group = ui.create("Anti Aim", "antibliv")
menu.builder_group = ui.create("Anti Aim", "antibliv builder")
menu.defensive_group = ui.create("Anti Aim", "antibliv defensive")
menu.config_group = ui.create("Anti Aim", "antibliv cfg")

local current_tab = "Anti-Aim"

menu.master = menu.group:switch("Enable antibliv", false)
menu.tab_aa = menu.group:button("[ Anti-Aim ]", nil)
menu.tab_vis = menu.group:button("[ Visuals ]", nil)
menu.tab_cfg = menu.group:button("[ Configs ]", nil)
menu.tab_misc = menu.group:button("[ Misc ]", nil)
menu.condition = menu.group:combo("Condition", conditions)

menu.defensive_enable = menu.defensive_group:switch("Defensive AA", false)
menu.defensive_pitch = menu.defensive_group:combo("Pitch", defensive_pitch)
menu.defensive_yaw = menu.defensive_group:combo("Yaw", defensive_yaw)

do
    local ok, ref = pcall(function()
        return menu.defensive_group:multi_combo("Apply on", defensive_states)
    end)

    if ok and ref ~= nil then
        menu.defensive_apply_on = ref
    end
end

menu.config_list = menu.config_group:list("Saved configs")
menu.config_name = menu.config_group:input("Config name"):reset()
menu.config_create = menu.config_group:button("Create", nil)
menu.config_save = menu.config_group:button("Save / Update", nil)
menu.config_load = menu.config_group:button("Load", nil)
menu.config_delete = menu.config_group:button("Delete", nil)
menu.preset_universal = menu.config_group:button("Preset: Universal Spam", nil)
menu.preset_resolver = menu.config_group:button("Preset: Anti-Resolver", nil)
menu.preset_movement = menu.config_group:button("Preset: Movement", nil)
menu.preset_defensive = menu.config_group:button("Preset: Defensive", nil)

menu.hitlog_group = ui.create("Anti Aim", "antibliv hitlogs")
menu.hitlog_enable = menu.hitlog_group:switch("Enable Hit Logs", false)
menu.hitlog_screen = menu.hitlog_group:switch("Show on Screen", true)
menu.hitlog_chat = menu.hitlog_group:switch("Print to Chat", true)
menu.hitlog_misses = menu.hitlog_group:switch("Track Misses", true)
menu.hitlog_max = menu.hitlog_group:slider("Max Entries", 1, 10, 5)
menu.hitlog_lifetime = menu.hitlog_group:slider("Entry Lifetime (s)", 2, 12, 6)
menu.hitlog_offset_x = menu.hitlog_group:slider("Offset X", 0, 4000, 20)
menu.hitlog_offset_y = menu.hitlog_group:slider("Offset Y", 0, 2400, 300)

menu.visuals_group = ui.create("Anti Aim", "antibliv visuals")

local watermark_elements = { "Title", "Username", "Ping", "Time", "FPS" }
menu.watermark_enable = menu.visuals_group:switch("Watermark", false)

menu.watermark_elements = nil
do
    local ok, ref = pcall(function()
        return menu.visuals_group:multi_combo("Watermark Elements", watermark_elements)
    end)
    if ok and ref ~= nil then
        menu.watermark_elements = ref
    end
end

menu.watermark_offset_x = menu.visuals_group:slider("Watermark Offset X", 0, 4000, 1700)
menu.watermark_offset_y = menu.visuals_group:slider("Watermark Offset Y", 0, 2400, 10)

menu.hitmarker_enable = menu.visuals_group:switch("Hit Marker", false)
menu.hitmarker_lethal = menu.visuals_group:switch("Hit Marker Lethal Hint", true)
menu.hitmarker_size = menu.visuals_group:slider("Hit Marker Size", 4, 24, 10)

menu.reset_positions = menu.visuals_group:button("Reset Watermark Position", nil)

menu.visuals_extra = ui.create("Anti Aim", "antibliv visuals plus")

menu.vp_aspect = menu.visuals_extra:switch("Aspect Ratio", false)
menu.vp_aspect_value = menu.visuals_extra:slider("Aspect Value", 100, 200, 177)

menu.vp_viewmodel = menu.visuals_extra:switch("Viewmodel", false)
menu.vp_vm_fov = menu.visuals_extra:slider("VM FOV", 0, 180, 68)
menu.vp_vm_x = menu.visuals_extra:slider("VM X", -180, 180, 0)
menu.vp_vm_y = menu.visuals_extra:slider("VM Y", -180, 180, 0)
menu.vp_vm_z = menu.visuals_extra:slider("VM Z", -180, 180, 0)

menu.vp_indicators = menu.visuals_extra:switch("Indicators", false)
menu.vp_ind_offset = menu.visuals_extra:slider("Indicators Offset", 0, 200, 32)

menu.vp_manual_arrows = menu.visuals_extra:switch("Manual Arrows", false)
menu.vp_manual_offset = menu.visuals_extra:slider("Arrows Offset", 5, 150, 40)

menu.vp_damage_ind = menu.visuals_extra:switch("Damage Indicator", false)
menu.vp_damage_offset = menu.visuals_extra:slider("Damage Offset", 2, 30, 8)

menu.vp_break_lc = menu.visuals_extra:switch("Break LC Indicator", false)

menu.vp_velocity = menu.visuals_extra:switch("Velocity Warning", false)

menu.vp_grenade_radius = menu.visuals_extra:switch("Grenade Radius", false)


menu.misc_group = ui.create("Anti Aim", "antibliv misc")
menu.nade_throw = menu.misc_group:switch("Nade Throw", false)
menu.air_lag = menu.misc_group:switch("Air Lag", false)
menu.air_lag_ticks = menu.misc_group:slider("Air Lag Ticks", 1, 19, 17)
menu.air_lag_pulse = menu.misc_group:slider("Fake Duck Pulse", 1, 16, 2)

menu.fast_ladder = menu.misc_group:switch("Fast Ladder", false)
menu.edge_stop = menu.misc_group:switch("Edge Stop", false)
menu.collision_air_duck = menu.misc_group:switch("Collision Air Duck", false)
menu.no_fall_damage = menu.misc_group:switch("No Fall Damage", false)
menu.super_toss = menu.misc_group:switch("Super Toss", false)
menu.clantag = menu.misc_group:switch("Clantag", false)
menu.trashtalk = menu.misc_group:switch("Trashtalk", false)

menu.auto_predict = menu.misc_group:switch("Auto Peek Predict", false)
menu.auto_predict_speed = menu.misc_group:slider("Max My Speed", 0, 100, 10)
menu.auto_predict_max_dist = menu.misc_group:slider("Max Enemy Distance", 100, 3000, 1500)
menu.auto_predict_min_approach = menu.misc_group:slider("Min Approach Speed", 0, 300, 80)

local state_menu = {}

local function build_state(name)
    local key = keyify(name)
    local g = menu.builder_group

    local enable
    if name == "On Key" then
        local ok, ref = pcall(function() return g:hotkey("Override Hotkey##" .. key) end)

        if ok and ref ~= nil then
            enable = ref
        else
            enable = g:switch("Override " .. name .. "##" .. key, false)
        end
    elseif name ~= "Global" then
        enable = g:switch("Override " .. name .. "##" .. key, false)
    end

    state_menu[key] = {
        enable = enable,
        yaw_mode = g:combo("Yaw##" .. key, yaw_modes),
        yaw_base = g:combo("Yaw Base##" .. key, yaw_bases),
        yaw_offset = g:slider("Offset##" .. key, -180, 180, 0),
        yaw_modifier = g:combo("Yaw Modifier##" .. key, yaw_modifiers),
        yaw_modifier_offset = g:slider("Modifier Offset##" .. key, -180, 180, 0),
        xway_ways = g:slider("X-Way Ways##" .. key, 3, 10, 5),
        xway_spread = g:slider("X-Way Spread##" .. key, -180, 180, 35),
        xway_speed = g:slider("X-Way Speed##" .. key, 1, 12, 2),
        xway_freeze_chance = g:slider("X-Way Freeze Chance##" .. key, 0, 100, 0),
        xway_freeze_time = g:slider("X-Way Freeze Time##" .. key, 1, 200, 30),
        pitch_mode = g:combo("Pitch##" .. key, pitch_modes),
        body_yaw = g:switch("Body Yaw##" .. key, true),
        body_inverter = g:switch("Inverter##" .. key, false),
        body_left_limit = g:slider("Left Limit##" .. key, 0, 60, 60),
        body_right_limit = g:slider("Right Limit##" .. key, 0, 60, 60),
        body_freestand = g:combo("Freestanding##" .. key, body_freestand),
        avoid_overlap = g:switch("Avoid overlap##" .. key, true),
        jitter = g:switch("Jitter##" .. key, false),
        randomize_jitter = g:switch("Randomize jitter##" .. key, false),
        jitter_delay = g:slider("Jitter Delay##" .. key, 1, 6, 1),
        jitter_left = g:slider("Add Left##" .. key, -180, 180, -20),
        jitter_right = g:slider("Add Right##" .. key, -180, 180, 20)
    }
end

for i = 1, #conditions do
    build_state(conditions[i])
end

local runtime = {
    side = 1,
    next_flip = 0,
    xway = {}
}

local nade_state = { preparing = false }

local function xway_state(key)
    local s = runtime.xway[key]

    if s == nil then
        s = { idx = 1, last_tick = 0, freeze_until = 0, freeze_active = false }
        runtime.xway[key] = s
    end

    return s
end

local function parse_store_blob(blob)
    if type(blob) ~= "string" or blob == "" then
        return nil
    end

    local ok, parsed = pcall(json.parse, blob)

    if ok and type(parsed) == "table" then
        return parsed
    end

    return nil
end

local CONFIG_FILE_NAME = "antibliv_configs.json"

local function try_read_file()
    local ok, content = pcall(function() return readfile(CONFIG_FILE_NAME) end)
    if not ok or type(content) ~= "string" or content == "" then return nil end
    local p_ok, parsed = pcall(json.parse, content)
    if p_ok and type(parsed) == "table" then return parsed end
    return nil
end

local function try_write_file(tbl)
    local ok, encoded = pcall(json.stringify, tbl)
    if not ok or type(encoded) ~= "string" then return false end
    local w_ok = pcall(function() writefile(CONFIG_FILE_NAME, encoded) end)
    return w_ok
end

local config_store = try_read_file()
    or parse_store_blob(db[CONFIG_DB_KEY])
    or (type(db[CONFIG_DB_KEY]) == "table" and db[CONFIG_DB_KEY])
    or parse_store_blob(db[LEGACY_CONFIG_DB_KEY])
    or (type(db[LEGACY_CONFIG_DB_KEY]) == "table" and db[LEGACY_CONFIG_DB_KEY])
    or {}

db[CONFIG_SELECTED_DB_KEY] = db[CONFIG_SELECTED_DB_KEY] or db[LEGACY_SELECTED_DB_KEY] or ""

local config_state = { names = {} }
local update_visibility

local function sync_config_db()
    local ok, encoded = pcall(json.stringify, config_store)

    if ok and type(encoded) == "string" then
        db[CONFIG_DB_KEY] = encoded
        db[LEGACY_CONFIG_DB_KEY] = encoded
    end

    try_write_file(config_store)

    db[CONFIG_SELECTED_DB_KEY] = db[CONFIG_SELECTED_DB_KEY] or ""
    db[LEGACY_SELECTED_DB_KEY] = db[CONFIG_SELECTED_DB_KEY]
end

local function selected_condition()
    return menu.condition:get() or conditions[1]
end

local function typed_name()
    return trim(menu.config_name:get())
end

local function list_index(value)
    if type(value) == "number" then
        return value
    end

    local ok, index = pcall(function() return value:get() end)

    if ok and type(index) == "number" then
        return index
    end

    return menu.config_list:get()
end

local function listed_name()
    return config_state.names[list_index()]
end

local function chosen_name()
    local name = typed_name()

    if name ~= "" then
        return name
    end

    return listed_name() or db[CONFIG_SELECTED_DB_KEY]
end

local function serialize_controls(controls)
    local data = {}

    for key, item in pairs(controls) do
        if item ~= nil then
            local ok, value = pcall(function() return item:get() end)

            if ok then
                data[key] = value
            end
        end
    end

    return data
end

local function safe_g(item)
    if item == nil then return nil end
    local ok, v = pcall(function() return item:get() end)
    if ok then return v end
    return nil
end

local function snapshot_config(name)
    local data = {
        name = name or "",
        version = 3,
        master = menu.master:get(),
        condition = menu.condition:get(),
        defensive = {
            enable = menu.defensive_enable:get(),
            pitch = menu.defensive_pitch:get(),
            yaw = menu.defensive_yaw:get(),
            apply_on = menu.defensive_apply_on and menu.defensive_apply_on:get() or nil
        },
        hitlogs = {
            enable = safe_g(menu.hitlog_enable),
            screen = safe_g(menu.hitlog_screen),
            chat = safe_g(menu.hitlog_chat),
            misses = safe_g(menu.hitlog_misses),
            max = safe_g(menu.hitlog_max),
            lifetime = safe_g(menu.hitlog_lifetime),
            offset_x = safe_g(menu.hitlog_offset_x),
            offset_y = safe_g(menu.hitlog_offset_y)
        },
        visuals = {
            watermark = safe_g(menu.watermark_enable),
            watermark_elements = safe_g(menu.watermark_elements),
            watermark_x = safe_g(menu.watermark_offset_x),
            watermark_y = safe_g(menu.watermark_offset_y),
            hitmarker = safe_g(menu.hitmarker_enable),
            hitmarker_lethal = safe_g(menu.hitmarker_lethal),
            hitmarker_size = safe_g(menu.hitmarker_size)
        },
        visuals_plus = {
            aspect = safe_g(menu.vp_aspect),
            aspect_value = safe_g(menu.vp_aspect_value),
            viewmodel = safe_g(menu.vp_viewmodel),
            vm_fov = safe_g(menu.vp_vm_fov),
            vm_x = safe_g(menu.vp_vm_x),
            vm_y = safe_g(menu.vp_vm_y),
            vm_z = safe_g(menu.vp_vm_z),
            indicators = safe_g(menu.vp_indicators),
            ind_offset = safe_g(menu.vp_ind_offset),
            manual_arrows = safe_g(menu.vp_manual_arrows),
            manual_offset = safe_g(menu.vp_manual_offset),
            damage_ind = safe_g(menu.vp_damage_ind),
            damage_offset = safe_g(menu.vp_damage_offset),
            break_lc = safe_g(menu.vp_break_lc),
            velocity = safe_g(menu.vp_velocity),
            grenade_radius = safe_g(menu.vp_grenade_radius)
        },
        misc = {
            nade_throw = safe_g(menu.nade_throw),
            air_lag = safe_g(menu.air_lag),
            air_lag_ticks = safe_g(menu.air_lag_ticks),
            air_lag_pulse = safe_g(menu.air_lag_pulse),
            fast_ladder = safe_g(menu.fast_ladder),
            edge_stop = safe_g(menu.edge_stop),
            collision_air_duck = safe_g(menu.collision_air_duck),
            no_fall_damage = safe_g(menu.no_fall_damage),
            super_toss = safe_g(menu.super_toss),
            clantag = safe_g(menu.clantag),
            trashtalk = safe_g(menu.trashtalk)
        },
        states = {}
    }

    for i = 1, #conditions do
        local key = keyify(conditions[i])
        data.states[key] = serialize_controls(state_menu[key])
    end

    return data
end

local function build_payload(name)
    return {
        name = name or "",
        author = current_username(),
        data = snapshot_config(name)
    }
end

local function encode_payload(payload)
    local ok, json_payload = pcall(json.stringify, payload)

    if not ok or type(json_payload) ~= "string" then
        return nil
    end

    return cipher:run(base64.encode(json_payload), 5)
end

local function decode_payload(token)
    local protected = trim(token)

    if protected == "" then
        return nil, "Paste config code first."
    end

    local decoded = base64.decode(cipher:undo(protected, 5))

    if type(decoded) ~= "string" or decoded == "" then
        return nil, "Config code is corrupted."
    end

    local ok, payload = pcall(json.parse, decoded)

    if not ok or type(payload) ~= "table" then
        return nil, "Failed to parse config code."
    end

    if type(payload.data) ~= "table" then
        payload = {
            name = payload.name or "",
            author = payload.author or "unknown",
            data = payload
        }
    end

    return payload
end

local function stored_to_payload(name, stored)
    if type(stored) == "string" then
        return decode_payload(stored)
    end

    if type(stored) == "table" then
        if type(stored.data) == "table" then
            return {
                name = stored.name or name or "",
                author = stored.author or "legacy",
                data = stored.data
            }
        end

        return {
            name = name or stored.name or "",
            author = stored.author or "legacy",
            data = stored
        }
    end

    return nil, "Config data is invalid."
end

local function apply_controls(controls, data)
    if type(data) ~= "table" then
        return
    end

    for key, value in pairs(data) do
        local item = controls[key]

        if item ~= nil and value ~= nil then
            pcall(function() item:set(value) end)
        end
    end
end

local function apply_config(config)
    if type(config) ~= "table" then
        return false, "Config data is missing."
    end

    if config.master ~= nil then
        menu.master:set(config.master)
    end

    if config.condition ~= nil then
        menu.condition:set(config.condition)
    end

    if type(config.defensive) == "table" then
        if config.defensive.enable ~= nil then
            menu.defensive_enable:set(config.defensive.enable)
        end

        if config.defensive.pitch ~= nil then
            menu.defensive_pitch:set(config.defensive.pitch)
        end

        if config.defensive.yaw ~= nil then
            menu.defensive_yaw:set(config.defensive.yaw)
        end

        if menu.defensive_apply_on and config.defensive.apply_on ~= nil then
            pcall(function() menu.defensive_apply_on:set(config.defensive.apply_on) end)
        end
    end

    if type(config.states) == "table" then
        for i = 1, #conditions do
            local key = keyify(conditions[i])
            apply_controls(state_menu[key], config.states[key])
        end
    end

    local function safe_s(item, value)
        if item == nil or value == nil then return end
        pcall(function() item:set(value) end)
    end

    if type(config.hitlogs) == "table" then
        local h = config.hitlogs
        safe_s(menu.hitlog_enable, h.enable)
        safe_s(menu.hitlog_screen, h.screen)
        safe_s(menu.hitlog_chat, h.chat)
        safe_s(menu.hitlog_misses, h.misses)
        safe_s(menu.hitlog_max, h.max)
        safe_s(menu.hitlog_lifetime, h.lifetime)
        safe_s(menu.hitlog_offset_x, h.offset_x)
        safe_s(menu.hitlog_offset_y, h.offset_y)
    end

    if type(config.visuals) == "table" then
        local v = config.visuals
        safe_s(menu.watermark_enable, v.watermark)
        safe_s(menu.watermark_elements, v.watermark_elements)
        safe_s(menu.watermark_offset_x, v.watermark_x)
        safe_s(menu.watermark_offset_y, v.watermark_y)
        safe_s(menu.hitmarker_enable, v.hitmarker)
        safe_s(menu.hitmarker_lethal, v.hitmarker_lethal)
        safe_s(menu.hitmarker_size, v.hitmarker_size)
    end

    if type(config.visuals_plus) == "table" then
        local p = config.visuals_plus
        safe_s(menu.vp_aspect, p.aspect)
        safe_s(menu.vp_aspect_value, p.aspect_value)
        safe_s(menu.vp_viewmodel, p.viewmodel)
        safe_s(menu.vp_vm_fov, p.vm_fov)
        safe_s(menu.vp_vm_x, p.vm_x)
        safe_s(menu.vp_vm_y, p.vm_y)
        safe_s(menu.vp_vm_z, p.vm_z)
        safe_s(menu.vp_indicators, p.indicators)
        safe_s(menu.vp_ind_offset, p.ind_offset)
        safe_s(menu.vp_manual_arrows, p.manual_arrows)
        safe_s(menu.vp_manual_offset, p.manual_offset)
        safe_s(menu.vp_damage_ind, p.damage_ind)
        safe_s(menu.vp_damage_offset, p.damage_offset)
        safe_s(menu.vp_break_lc, p.break_lc)
        safe_s(menu.vp_velocity, p.velocity)
        safe_s(menu.vp_grenade_radius, p.grenade_radius)
    end

    if type(config.misc) == "table" then
        local m = config.misc
        safe_s(menu.nade_throw, m.nade_throw)
        safe_s(menu.air_lag, m.air_lag)
        safe_s(menu.air_lag_ticks, m.air_lag_ticks)
        safe_s(menu.air_lag_pulse, m.air_lag_pulse)
        safe_s(menu.fast_ladder, m.fast_ladder)
        safe_s(menu.edge_stop, m.edge_stop)
        safe_s(menu.collision_air_duck, m.collision_air_duck)
        safe_s(menu.no_fall_damage, m.no_fall_damage)
        safe_s(menu.super_toss, m.super_toss)
        safe_s(menu.clantag, m.clantag)
        safe_s(menu.trashtalk, m.trashtalk)
    end

    update_visibility()
    return true
end

local function refresh_config_list(selected_name)
    config_state.names = {}

    for name in pairs(config_store) do
        config_state.names[#config_state.names + 1] = name
    end

    table.sort(config_state.names, function(a, b)
        return a:lower() < b:lower()
    end)

    local entries = config_state.names

    if #entries == 0 then
        db[CONFIG_SELECTED_DB_KEY] = ""
        sync_config_db()
        menu.config_list:update({})
        return
    end

    menu.config_list:update(entries)

    local selected_index = 1

    if selected_name ~= nil and selected_name ~= "" then
        for i = 1, #entries do
            if entries[i] == selected_name then
                selected_index = i
                break
            end
        end
    end

    menu.config_list:set(selected_index)
    db[CONFIG_SELECTED_DB_KEY] = entries[selected_index]
    sync_config_db()
end

local function create_named(name)
    if name == nil or name == "" then
        notify("Enter config name first.")
        return
    end

    if config_store[name] ~= nil then
        notify(("Config '%s' already exists. Use Save / Update."):format(name))
        return
    end

    local encoded = encode_payload(build_payload(name))

    if encoded == nil then
        notify("Failed to create config.")
        return
    end

    config_store[name] = encoded
    db[CONFIG_SELECTED_DB_KEY] = name
    sync_config_db()
    menu.config_name:set(name)
    refresh_config_list(name)
    notify(("Created config '%s'."):format(name))
end

local function save_named(name)
    if name == nil or name == "" then
        notify("Enter config name first.")
        return
    end

    local encoded = encode_payload(build_payload(name))

    if encoded == nil then
        notify("Failed to save config.")
        return
    end

    config_store[name] = encoded
    db[CONFIG_SELECTED_DB_KEY] = name
    sync_config_db()
    menu.config_name:set(name)
    refresh_config_list(name)
    notify(("Saved config '%s'."):format(name))
end

local function load_named(name)
    if name == nil or name == "" then
        notify("Select config first.")
        return
    end

    local stored = config_store[name]

    if stored == nil then
        notify(("Config '%s' was not found."):format(name))
        return
    end

    local payload, err = stored_to_payload(name, stored)

    if payload == nil then
        notify(err)
        return
    end

    local ok, message = apply_config(payload.data)

    if not ok then
        notify(message)
        return
    end

    db[CONFIG_SELECTED_DB_KEY] = name
    menu.config_name:set(name)
    refresh_config_list(name)
    notify(("Loaded config '%s'."):format(name))
end

local function delete_named(name)
    if name == nil or name == "" then
        notify("Select config first.")
        return
    end

    if config_store[name] == nil then
        notify(("Config '%s' was not found."):format(name))
        return
    end

    config_store[name] = nil

    if db[CONFIG_SELECTED_DB_KEY] == name then
        db[CONFIG_SELECTED_DB_KEY] = ""
    end

    sync_config_db()
    menu.config_name:set("")
    refresh_config_list("")
    notify(("Deleted config '%s'."):format(name))
end

local function reset_overrides()
    refs.yaw:override()
    refs.yaw_base:override()
    refs.yaw_offset:override()
    refs.yaw_modifier:override()
    refs.yaw_modifier_offset:override()
    refs.body_yaw:override()
    refs.body_inverter:override()
    refs.body_options:override()
    refs.body_left_limit:override()
    refs.body_right_limit:override()
    refs.body_freestand:override()
    refs.hidden_yaw:override()
    refs.pitch:override()
end

update_visibility = function()
    local enabled = menu.master:get()
    local active = keyify(selected_condition())

    local on_aa = enabled and current_tab == "Anti-Aim"
    local on_visuals = enabled and current_tab == "Visuals"
    local on_cfg = enabled and current_tab == "Configs"
    local on_misc = enabled and current_tab == "Misc"

    menu.tab_aa:visibility(enabled)
    menu.tab_vis:visibility(enabled)
    menu.tab_cfg:visibility(enabled)
    menu.tab_misc:visibility(enabled)
    menu.condition:visibility(on_aa)

    menu.nade_throw:visibility(on_misc)
    menu.air_lag:visibility(on_misc)
    local airlag_on = on_misc and menu.air_lag:get()
    menu.air_lag_ticks:visibility(airlag_on)
    menu.air_lag_pulse:visibility(airlag_on)
    menu.fast_ladder:visibility(on_misc)
    menu.edge_stop:visibility(on_misc)
    menu.collision_air_duck:visibility(on_misc)
    menu.no_fall_damage:visibility(on_misc)
    menu.super_toss:visibility(on_misc)
    menu.clantag:visibility(on_misc)
    menu.trashtalk:visibility(on_misc)
    menu.auto_predict:visibility(on_misc)
    local ap_on = on_misc and menu.auto_predict:get()
    menu.auto_predict_speed:visibility(ap_on)
    menu.auto_predict_max_dist:visibility(ap_on)
    menu.auto_predict_min_approach:visibility(ap_on)

    menu.defensive_enable:visibility(on_aa)
    local def_visible = on_aa and menu.defensive_enable:get()
    menu.defensive_pitch:visibility(def_visible)
    menu.defensive_yaw:visibility(def_visible)
    if menu.defensive_apply_on then
        menu.defensive_apply_on:visibility(def_visible)
    end

    menu.config_list:visibility(on_cfg)
    menu.config_name:visibility(on_cfg)
    menu.config_create:visibility(on_cfg)
    menu.config_save:visibility(on_cfg)
    menu.config_load:visibility(on_cfg)
    menu.config_delete:visibility(on_cfg)
    menu.preset_universal:visibility(on_cfg)
    menu.preset_resolver:visibility(on_cfg)
    menu.preset_movement:visibility(on_cfg)
    menu.preset_defensive:visibility(on_cfg)

    menu.hitlog_enable:visibility(on_visuals)
    local hl_on = on_visuals and menu.hitlog_enable:get()
    menu.hitlog_screen:visibility(hl_on)
    menu.hitlog_chat:visibility(hl_on)
    menu.hitlog_misses:visibility(hl_on)
    menu.hitlog_max:visibility(hl_on)
    menu.hitlog_lifetime:visibility(hl_on)
    menu.hitlog_offset_x:visibility(false)
    menu.hitlog_offset_y:visibility(false)

    menu.watermark_enable:visibility(on_visuals)
    local wm_on = on_visuals and menu.watermark_enable:get()
    if menu.watermark_elements then menu.watermark_elements:visibility(wm_on) end
    menu.watermark_offset_x:visibility(false)
    menu.watermark_offset_y:visibility(false)

    menu.hitmarker_enable:visibility(on_visuals)
    local hm_on = on_visuals and menu.hitmarker_enable:get()
    menu.hitmarker_lethal:visibility(hm_on)
    menu.hitmarker_size:visibility(hm_on)

    menu.vp_aspect:visibility(on_visuals)
    menu.vp_aspect_value:visibility(on_visuals and menu.vp_aspect:get())
    menu.vp_viewmodel:visibility(on_visuals)
    local vm_on = on_visuals and menu.vp_viewmodel:get()
    menu.vp_vm_fov:visibility(vm_on)
    menu.vp_vm_x:visibility(vm_on)
    menu.vp_vm_y:visibility(vm_on)
    menu.vp_vm_z:visibility(vm_on)
    menu.vp_indicators:visibility(on_visuals)
    menu.vp_ind_offset:visibility(on_visuals and menu.vp_indicators:get())
    menu.vp_manual_arrows:visibility(on_visuals)
    menu.vp_manual_offset:visibility(on_visuals and menu.vp_manual_arrows:get())
    menu.vp_damage_ind:visibility(on_visuals)
    menu.vp_damage_offset:visibility(on_visuals and menu.vp_damage_ind:get())
    menu.vp_break_lc:visibility(on_visuals)
    menu.vp_velocity:visibility(on_visuals)
    menu.vp_grenade_radius:visibility(on_visuals)

    menu.reset_positions:visibility(on_visuals)

    for i = 1, #conditions do
        local key = keyify(conditions[i])
        local c = state_menu[key]
        local selected = on_aa and key == active

        if c.enable ~= nil then
            c.enable:visibility(selected)
        end

        c.yaw_mode:visibility(selected)
        c.yaw_base:visibility(selected)
        c.yaw_offset:visibility(selected)
        c.yaw_modifier:visibility(selected)
        c.pitch_mode:visibility(selected)
        c.body_yaw:visibility(selected)
        c.body_freestand:visibility(selected and c.body_yaw:get())
        c.avoid_overlap:visibility(selected and c.body_yaw:get())
        c.jitter:visibility(selected and c.body_yaw:get())

        local modifier = c.yaw_modifier:get()
        local modifier_visible = selected and modifier ~= "Disabled"
        local xway_visible = selected and modifier == "X-Way"
        local native_offset_visible = modifier_visible and native_modifiers[modifier] == true and modifier ~= "Disabled"

        c.yaw_modifier_offset:visibility(native_offset_visible)
        c.xway_ways:visibility(xway_visible)
        c.xway_spread:visibility(xway_visible)
        c.xway_speed:visibility(xway_visible)
        c.xway_freeze_chance:visibility(xway_visible)
        c.xway_freeze_time:visibility(xway_visible and c.xway_freeze_chance:get() > 0)

        local body_visible = selected and c.body_yaw:get()
        c.body_inverter:visibility(body_visible)
        c.body_left_limit:visibility(body_visible)
        c.body_right_limit:visibility(body_visible)

        local jitter_visible = body_visible and c.jitter:get()
        c.randomize_jitter:visibility(jitter_visible)
        c.jitter_left:visibility(jitter_visible)
        c.jitter_right:visibility(jitter_visible)
        c.jitter_delay:visibility(jitter_visible)
    end
end

local function detect_condition(player)
    local on_key = state_menu.OnKey

    if on_key ~= nil and on_key.enable ~= nil then
        local ok, pressed = pcall(function() return on_key.enable:get() end)

        if ok and pressed == true then
            return "On Key"
        end
    end

    local flags = player.m_fFlags or 0
    local on_ground = bit.band(flags, 1) == 1
    local ducked = (player.m_flDuckAmount or 0) > 0.7 or refs.fake_duck:get()
    local velocity = player.m_vecVelocity and #player.m_vecVelocity or 0

    if not on_ground and ducked then
        return "Crouching Air"
    end

    if not on_ground then
        return "Air"
    end

    if ducked then
        return "Ducking"
    end

    if refs.slow_walk:get() then
        return "Slowwalking"
    end

    if velocity > 5 then
        return "Moving"
    end

    return "Standing"
end

local function pick_controls(player)
    local key = keyify(detect_condition(player))
    local c = state_menu[key]

    if c ~= nil and c.enable ~= nil then
        local ok, active = pcall(function() return c.enable:get() end)

        if ok and active then
            return c, key
        end

        return state_menu.Global, "Global"
    end

    if c ~= nil then
        return c, key
    end

    return state_menu.Global, "Global"
end

local function apply_body_freestand(mode_name)
    refs.body_freestand:override(body_freestand_map[mode_name] or "Off")
end

local function body_options_for(controls)
    local options = {}

    if controls.avoid_overlap:get() then
        options[#options + 1] = "Avoid Overlap"
    end

    if controls.jitter:get() then
        options[#options + 1] = "Jitter"
    end

    return options
end

local function apply_pitch(mode)
    if mode == nil or mode == "Default" then
        refs.pitch:override()
        return
    end

    pcall(function() refs.pitch:override(mode) end)
end

local function defensive_allowed(active_key)
    if menu.defensive_apply_on == nil then
        return true
    end

    local ok, selection = pcall(function() return menu.defensive_apply_on:get() end)

    if not ok or type(selection) ~= "table" or #selection == 0 then
        return true
    end

    return contains(selection, active_key)
end

local function apply_defensive(active_key)
    if menu.nade_throw and menu.nade_throw:get() and nade_state and nade_state.preparing then
        refs.hidden_yaw:override()
        return
    end

    if not menu.defensive_enable:get() or not defensive_allowed(active_key) then
        refs.hidden_yaw:override()
        return
    end

    refs.hidden_yaw:override(true)

    local pitch = menu.defensive_pitch:get()
    local yaw = menu.defensive_yaw:get()

    if pitch == "Zero" then
        pcall(function() rage.antiaim:override_hidden_pitch(0) end)
    elseif pitch == "Up" then
        pcall(function() rage.antiaim:override_hidden_pitch(-89) end)
    elseif pitch == "Down" then
        pcall(function() rage.antiaim:override_hidden_pitch(89) end)
    elseif pitch == "Random" then
        pcall(function() rage.antiaim:override_hidden_pitch(utils.random_int(-89, 89)) end)
    end

    if yaw == "Sideways" then
        pcall(function() rage.antiaim:override_hidden_yaw_offset(runtime.side == 1 and 90 or -90) end)
    elseif yaw == "Forward" then
        pcall(function() rage.antiaim:override_hidden_yaw_offset(0) end)
    elseif yaw == "Backward" then
        pcall(function() rage.antiaim:override_hidden_yaw_offset(180) end)
    elseif yaw == "Spin" then
        pcall(function() rage.antiaim:override_hidden_yaw_offset(normalize_yaw(globals.tickcount * 18)) end)
    elseif yaw == "Random" then
        pcall(function() rage.antiaim:override_hidden_yaw_offset(utils.random_int(-180, 180)) end)
    end
end

local function step_xway(state, ways, speed, freeze_chance, freeze_time)
    local tick = globals.tickcount

    if freeze_chance > 0 then
        if state.freeze_active then
            if tick >= state.freeze_until then
                state.freeze_active = false
            else
                return state.idx
            end
        elseif utils.random_int(1, 100) <= freeze_chance then
            state.freeze_active = true
            state.freeze_until = tick + freeze_time
            return state.idx
        end
    end

    if state.last_tick == 0 or tick - state.last_tick >= speed then
        state.idx = (state.idx % ways) + 1
        state.last_tick = tick
    end

    return state.idx
end

local function compute_xway_offset(controls, key_used)
    local ways = math.floor(controls.xway_ways:get())
    if ways < 2 then return 0 end

    local spread = controls.xway_spread:get()
    local speed = math.floor(controls.xway_speed:get())
    local freeze_chance = math.floor(controls.xway_freeze_chance:get())
    local freeze_time = math.floor(controls.xway_freeze_time:get())

    local state = xway_state(key_used)
    local idx = step_xway(state, ways, speed, freeze_chance, freeze_time)

    local span = math.abs(spread)
    local step = (span * 2) / (ways - 1)
    local value = -span + step * (idx - 1)

    if spread < 0 then
        value = -value
    end

    return value
end

local function apply_builder(player)
    local controls, key_used = pick_controls(player)
    local modifier = controls.yaw_modifier:get()
    local is_native = native_modifiers[modifier] == true

    local yaw_offset = controls.yaw_offset:get()

    if not is_native then
        if modifier == "X-Way" then
            yaw_offset = yaw_offset + compute_xway_offset(controls, key_used)
        end
    end

    if controls.jitter:get() then
        local delay = controls.jitter_delay:get()

        if globals.tickcount >= runtime.next_flip then
            runtime.side = runtime.side * -1
            runtime.next_flip = globals.tickcount + delay
        end

        local left = controls.jitter_left:get()
        local right = controls.jitter_right:get()

        if controls.randomize_jitter:get() then
            local lo = math.min(left, right)
            local hi = math.max(left, right)
            left = utils.random_int(lo, hi)
            right = utils.random_int(lo, hi)
        end

        yaw_offset = yaw_offset + (runtime.side == 1 and left or right)
    end

    refs.yaw:override(controls.yaw_mode:get())
    refs.yaw_base:override(controls.yaw_base:get())
    refs.yaw_offset:override(normalize_yaw(yaw_offset))

    if is_native then
        refs.yaw_modifier:override(modifier)
        refs.yaw_modifier_offset:override(controls.yaw_modifier_offset:get())
    else
        refs.yaw_modifier:override("Disabled")
        refs.yaw_modifier_offset:override(0)
    end

    refs.body_yaw:override(controls.body_yaw:get())
    refs.body_inverter:override(controls.body_inverter:get())
    refs.body_left_limit:override(clamp(controls.body_left_limit:get(), 0, 60))
    refs.body_right_limit:override(clamp(controls.body_right_limit:get(), 0, 60))
    refs.body_options:override(body_options_for(controls))
    apply_body_freestand(controls.body_freestand:get())
    apply_pitch(controls.pitch_mode:get())
    apply_defensive(key_used)
end

menu.config_list:set_callback(function(item)
    local name = config_state.names[list_index(item)]

    if name ~= nil then
        db[CONFIG_SELECTED_DB_KEY] = name
        db[LEGACY_SELECTED_DB_KEY] = name
    end
end, true)

menu.config_create:set_callback(function()
    create_named(typed_name())
end)

menu.config_save:set_callback(function()
    save_named(chosen_name())
end)

menu.config_load:set_callback(function()
    load_named(chosen_name())
end)

menu.config_delete:set_callback(function()
    delete_named(chosen_name())
end)


local function mk(o)
    o = o or {}
    local s = {
        enable = o.enable ~= false,
        yaw_mode = o.yaw_mode or "Backward",
        yaw_base = o.yaw_base or "Local View",
        yaw_offset = o.yaw_offset or 0,
        yaw_modifier = o.yaw_modifier or "Disabled",
        yaw_modifier_offset = o.yaw_modifier_offset or 0,
        xway_ways = o.xway_ways or 5,
        xway_spread = o.xway_spread or 35,
        xway_speed = o.xway_speed or 2,
        xway_freeze_chance = o.xway_freeze_chance or 0,
        xway_freeze_time = o.xway_freeze_time or 30,
        pitch_mode = o.pitch_mode or "Default",
        body_yaw = o.body_yaw ~= false,
        body_inverter = o.body_inverter or false,
        body_left_limit = o.body_left_limit or 60,
        body_right_limit = o.body_right_limit or 60,
        body_freestand = o.body_freestand or "Off",
        avoid_overlap = o.avoid_overlap ~= false,
        jitter = o.jitter or false,
        randomize_jitter = o.randomize_jitter or false,
        jitter_delay = o.jitter_delay or 1,
        jitter_left = o.jitter_left or -20,
        jitter_right = o.jitter_right or 20
    }
    return s
end

local builtin_presets = {
    ["Universal Spam"] = {
        master = true,
        condition = "Global",
        defensive = { enable = true, pitch = "Default", yaw = "Sideways",
                      apply_on = { "Standing", "Slowwalking", "Ducking" } },
        states = {
            Global = mk(),
            Standing = mk({ yaw_base = "At Target", yaw_modifier = "Center",
                            yaw_modifier_offset = 12, body_freestand = "Default",
                            jitter = true, jitter_delay = 2, jitter_left = -18, jitter_right = 18 }),
            Moving = mk({ yaw_offset = -8, yaw_modifier = "Offset",
                          yaw_modifier_offset = 35,
                          body_left_limit = 45, body_right_limit = 45 }),
            Slowwalking = mk({ yaw_base = "At Target", yaw_modifier = "3-Way",
                               yaw_modifier_offset = 25, body_freestand = "Default",
                               jitter = true, jitter_delay = 1, jitter_left = -15, jitter_right = 15 }),
            Ducking = mk({ yaw_base = "At Target", yaw_modifier = "5-Way",
                           yaw_modifier_offset = 30, body_freestand = "Default",
                           jitter = true, jitter_delay = 2, jitter_left = -25, jitter_right = 25 }),
            Air = mk({ yaw_base = "At Target", yaw_modifier = "Random",
                       yaw_modifier_offset = 15, pitch_mode = "Down", body_yaw = false }),
            CrouchingAir = mk({ yaw_base = "At Target", yaw_modifier = "3-Way",
                                yaw_modifier_offset = 20,
                                body_left_limit = 50, body_right_limit = 50 }),
            OnKey = mk({ enable = false })
        }
    },
    ["Anti-Resolver"] = {
        master = true,
        condition = "Global",
        defensive = { enable = true, pitch = "Random", yaw = "Random",
                      apply_on = { "Standing", "Crouching Air", "Ducking" } },
        states = {
            Global = mk(),
            Standing = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                            xway_ways = 7, xway_spread = 45, xway_speed = 3,
                            xway_freeze_chance = 22, xway_freeze_time = 45,
                            body_inverter = true, body_freestand = "Default",
                            jitter = true, jitter_delay = 2, jitter_left = -20, jitter_right = 20 }),
            Moving = mk({ yaw_modifier = "Random", yaw_modifier_offset = 40,
                          body_left_limit = 45, body_right_limit = 45 }),
            Slowwalking = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                               xway_ways = 5, xway_spread = 30, xway_speed = 2,
                               body_left_limit = 55, body_right_limit = 55,
                               jitter = true, jitter_delay = 1, jitter_left = -12, jitter_right = 12 }),
            Ducking = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                           xway_ways = 9, xway_spread = 50, xway_speed = 2,
                           xway_freeze_chance = 18, xway_freeze_time = 30,
                           body_inverter = true, body_freestand = "Default" }),
            Air = mk({ yaw_base = "At Target", yaw_modifier = "Random",
                       yaw_modifier_offset = 25, pitch_mode = "Down", body_yaw = false }),
            CrouchingAir = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                                xway_ways = 5, xway_spread = 35, xway_speed = 2,
                                body_left_limit = 50, body_right_limit = 50 }),
            OnKey = mk({ enable = false })
        }
    },
    ["Movement Focused"] = {
        master = true,
        condition = "Global",
        defensive = { enable = true, pitch = "Default", yaw = "Sideways",
                      apply_on = { "Standing", "Slowwalking", "Moving" } },
        states = {
            Global = mk(),
            Standing = mk({ yaw_modifier = "5-Way", yaw_modifier_offset = 22,
                            body_left_limit = 55, body_right_limit = 55,
                            jitter = true, jitter_delay = 3, jitter_left = -20, jitter_right = 20 }),
            Moving = mk({ yaw_modifier = "3-Way", yaw_modifier_offset = 30,
                          body_inverter = true,
                          body_left_limit = 50, body_right_limit = 50,
                          jitter = true, jitter_delay = 1, jitter_left = -10, jitter_right = 10 }),
            Slowwalking = mk({ yaw_modifier = "Center", yaw_modifier_offset = 15,
                               body_freestand = "Default", pitch_mode = "Minimal",
                               jitter = true, jitter_delay = 2, jitter_left = -18, jitter_right = 18 }),
            Ducking = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                           xway_ways = 5, xway_spread = 40, xway_speed = 2,
                           body_freestand = "Default",
                           jitter = true, jitter_delay = 2, jitter_left = -22, jitter_right = 22 }),
            Air = mk({ yaw_base = "At Target", yaw_modifier = "Random",
                       yaw_modifier_offset = 30, pitch_mode = "Down", body_yaw = false }),
            CrouchingAir = mk({ yaw_base = "At Target", yaw_modifier = "Center",
                                yaw_modifier_offset = 18,
                                body_left_limit = 45, body_right_limit = 45 }),
            OnKey = mk({ enable = false })
        }
    },
    ["Defensive Heavy"] = {
        master = true,
        condition = "Global",
        defensive = { enable = true, pitch = "Down", yaw = "Spin",
                      apply_on = { "Standing", "Slowwalking", "Ducking", "Crouching Air" } },
        states = {
            Global = mk(),
            Standing = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                            xway_ways = 5, xway_spread = 35, xway_speed = 2,
                            xway_freeze_chance = 12, xway_freeze_time = 40,
                            body_freestand = "Default",
                            jitter = true, jitter_delay = 2, jitter_left = -15, jitter_right = 15 }),
            Moving = mk({ yaw_modifier = "Offset", yaw_modifier_offset = 25,
                          body_left_limit = 45, body_right_limit = 45 }),
            Slowwalking = mk({ yaw_base = "At Target", yaw_modifier = "3-Way",
                               yaw_modifier_offset = 20, body_freestand = "Default",
                               jitter = true, jitter_delay = 1, jitter_left = -12, jitter_right = 12 }),
            Ducking = mk({ yaw_base = "At Target", yaw_modifier = "5-Way",
                           yaw_modifier_offset = 28, body_freestand = "Default",
                           jitter = true, jitter_delay = 2, jitter_left = -25, jitter_right = 25 }),
            Air = mk({ yaw_base = "At Target", yaw_modifier = "Random",
                       yaw_modifier_offset = 20, pitch_mode = "Down", body_yaw = false }),
            CrouchingAir = mk({ yaw_base = "At Target", yaw_modifier = "X-Way",
                                xway_ways = 4, xway_spread = 30, xway_speed = 2,
                                body_freestand = "Default",
                                body_left_limit = 55, body_right_limit = 55 }),
            OnKey = mk({ enable = false })
        }
    }
}

local function apply_preset_by_name(name)
    local preset = builtin_presets[name]

    if preset == nil then
        notify(("Preset '%s' not found."):format(name))
        return
    end

    local ok, err = apply_config(preset)

    if not ok then
        notify(err or "Failed to apply preset.")
        return
    end

    notify(("Applied preset '%s'."):format(name))
end

menu.preset_universal:set_callback(function() apply_preset_by_name("Universal Spam") end)
menu.preset_resolver:set_callback(function() apply_preset_by_name("Anti-Resolver") end)
menu.preset_movement:set_callback(function() apply_preset_by_name("Movement Focused") end)
menu.preset_defensive:set_callback(function() apply_preset_by_name("Defensive Heavy") end)

menu.reset_positions:set_callback(function()
    menu.hitlog_offset_x:set(20)
    menu.hitlog_offset_y:set(300)
    menu.watermark_offset_x:set(1700)
    menu.watermark_offset_y:set(10)
end)

menu.master:set_callback(update_visibility)
menu.condition:set_callback(update_visibility)
menu.tab_aa:set_callback(function() current_tab = "Anti-Aim"; update_visibility() end)
menu.tab_vis:set_callback(function() current_tab = "Visuals"; update_visibility() end)
menu.tab_cfg:set_callback(function() current_tab = "Configs"; update_visibility() end)
menu.tab_misc:set_callback(function() current_tab = "Misc"; update_visibility() end)
menu.nade_throw:set_callback(update_visibility)
menu.air_lag:set_callback(update_visibility)
menu.hitlog_enable:set_callback(update_visibility)
menu.watermark_enable:set_callback(update_visibility)
menu.hitmarker_enable:set_callback(update_visibility)
menu.vp_aspect:set_callback(update_visibility)
menu.vp_viewmodel:set_callback(update_visibility)
menu.vp_indicators:set_callback(update_visibility)
menu.vp_manual_arrows:set_callback(update_visibility)
menu.vp_damage_ind:set_callback(update_visibility)
menu.defensive_enable:set_callback(update_visibility)

for _, controls in pairs(state_menu) do
    for _, item in pairs(controls) do
        if item ~= nil then
            pcall(function() item:set_callback(update_visibility) end)
        end
    end
end

sync_config_db()
refresh_config_list(db[CONFIG_SELECTED_DB_KEY])

if db[CONFIG_SELECTED_DB_KEY] ~= "" then
    menu.config_name:set(db[CONFIG_SELECTED_DB_KEY])
end

update_visibility()

local createmove_handlers = {}
local function add_createmove(name, fn)
    createmove_handlers[#createmove_handlers + 1] = { name = name, fn = fn }
end

events.createmove:set(function(cmd)
    for i = 1, #createmove_handlers do
        local h = createmove_handlers[i]
        local ok, err = pcall(h.fn, cmd)
        if not ok then
            print("[antibliv.aa] createmove[" .. h.name .. "] error: " .. tostring(err))
        end
    end
end)

add_createmove("builder", function()
    if not menu.master:get() then
        reset_overrides()
        return
    end

    local player = entity.get_local_player()

    if player == nil or not player:is_alive() then
        reset_overrides()
        return
    end

    apply_builder(player)
end)

local hitgroup_names = {
    [0] = "Generic",
    [1] = "Head",
    [2] = "Chest",
    [3] = "Stomach",
    [4] = "Left Arm",
    [5] = "Right Arm",
    [6] = "Left Leg",
    [7] = "Right Leg",
    [10] = "Gear"
}

local hitlog_history = {}
local pending_shots = {}

local function safe_get(t, ...)
    local node = t
    for i = 1, select("#", ...) do
        if type(node) ~= "table" then return nil end
        node = node[(select(i, ...))]
    end
    return node
end

local function push_hitlog(entry)
    entry.time = globals.realtime
    table.insert(hitlog_history, 1, entry)
    local max = math.floor(menu.hitlog_max:get())
    while #hitlog_history > max do
        table.remove(hitlog_history)
    end
end

local function name_for(target)
    if target == nil then return "?" end
    local ok, n = pcall(function() return entity.get_player_name(target) end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return "?"
end

local function resolve_target(target_field)
    if target_field == nil then return nil end
    local ok, ent = pcall(function() return entity.get(target_field, true) end)
    if ok and ent ~= nil then return ent end
    return nil
end

local function entity_name(ent)
    if ent == nil then return "?" end
    local ok, n = pcall(function() return ent:get_name() end)
    if ok and type(n) == "string" and n ~= "" then return n end
    ok, n = pcall(function() return entity.get_player_name(ent) end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return "?"
end

local function entity_hp(ent)
    if ent == nil then return 100 end
    local ok, hp = pcall(function() return ent.m_iHealth end)
    if ok and type(hp) == "number" then return hp end
    return 100
end

local function notify_chat(text, kind)
    if not menu.hitlog_chat:get() then return end
    local is_hit = kind ~= "miss"
    local prefix = is_hit and "HIT" or "MISS"

    local ok = pcall(function()
        client.color_log(120, 180, 255, "[antibliv]\0")
        if is_hit then
            client.color_log(90, 220, 120, " " .. prefix .. " " .. text .. "\0")
        else
            client.color_log(220, 80, 90, " " .. prefix .. " " .. text .. "\0")
        end
    end)

    if not ok then
        print(("[antibliv] %s %s"):format(prefix, text))
    end
end

local hitmarker = { time = 0, lethal = false }

pcall(function()
    events.aim_ack:set(function(e)
        local ok, err = pcall(function()
            local target = resolve_target(safe_get(e, "target"))
            local state = safe_get(e, "state")
            local is_miss = state ~= nil and state ~= ""
            local hitgroup = safe_get(e, "hitgroup") or 0
            local wanted_hg = safe_get(e, "wanted_hitgroup") or 0
            local damage = safe_get(e, "damage") or 0
            local wanted_damage = safe_get(e, "wanted_damage") or 0
            local hitchance = safe_get(e, "hitchance") or 0
            local backtrack = safe_get(e, "backtrack") or 0
            local target_name = entity_name(target)
            local hp_left = entity_hp(target)

            if not is_miss and menu.hitmarker_enable:get() then
                hitmarker.time = globals.realtime
                hitmarker.lethal = hp_left <= 0
            end

            if not menu.hitlog_enable:get() then return end
            if is_miss and not menu.hitlog_misses:get() then return end

            local hg_name = hitgroup_names[hitgroup] or ("Hg " .. tostring(hitgroup))
            local wanted_name = hitgroup_names[wanted_hg] or "?"

            local entry
            if is_miss then
                entry = {
                    kind = "miss",
                    title = ("miss %s"):format(target_name),
                    detail = ("%s · wanted %s · hc %d%% · bt %dt"):format(
                        tostring(state), wanted_name, hitchance, backtrack)
                }
            else
                entry = {
                    kind = "hit",
                    title = ("hit %s in %s for %d"):format(target_name, hg_name, damage),
                    detail = ("hp %d · aimed %s · hc %d%% · bt %dt"):format(
                        hp_left, wanted_name, hitchance, backtrack)
                }
                if damage ~= wanted_damage and wanted_damage > 0 then
                    entry.detail = entry.detail .. (" · want %d"):format(wanted_damage)
                end
            end

            push_hitlog(entry)
            notify_chat(entry.title .. " · " .. entry.detail, entry.kind)
        end)
        if not ok then
            print("[antibliv.aa] aim_ack error: " .. tostring(err))
        end
    end)
end)

local hitlog_font_title
local hitlog_font_detail
pcall(function() hitlog_font_title = render.create_font("Verdana", 13, 700) end)
pcall(function() hitlog_font_detail = render.create_font("Verdana", 11, 400) end)
if hitlog_font_title == nil then hitlog_font_title = 1 end
if hitlog_font_detail == nil then hitlog_font_detail = 1 end
local hitlog_font = hitlog_font_title

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function pack_color(r, g, b, a)
    local ok, c = pcall(function() return color(r, g, b, a or 255) end)
    if ok and c then return c end
    return { r = r, g = g, b = b, a = a or 255 }
end

local function vec2(x, y)
    local ok, v = pcall(function() return vector(x, y) end)
    if ok and v then return v end
    return { x = x, y = y }
end

local function draw_rect(x, y, w, h, col, rounding)
    pcall(render.rect, vec2(x, y), vec2(x + w, y + h), col, rounding or 0)
end

local function draw_shadow(x, y, w, h, col, radius, rounding)
    pcall(render.shadow, vec2(x, y), vec2(x + w, y + h), col, radius or 20, 0, rounding or 0)
end

local function draw_text(font, x, y, col, text, alignment)
    pcall(render.text, font, vec2(x, y), col, alignment or "", text)
end

local function draw_line(x1, y1, x2, y2, col)
    pcall(render.line, vec2(x1, y1), vec2(x2, y2), col)
end

local function measure(font, text)
    local ok, m = pcall(function() return render.measure_text(font, "", text) end)
    if ok and m then
        return (m.x or 0), (m.y or 14)
    end
    return #text * 7, 14
end

local function draw_panel(x, y, w, h, accent_col)
    local bg_dark = pack_color(15, 15, 20, 230)
    local bg_glow = pack_color(120, 180, 255, 18)
    local shadow_col = pack_color(0, 0, 0, 90)
    local accent = accent_col or pack_color(120, 180, 255, 255)
    draw_shadow(x - 4, y - 2, w + 8, h + 6, shadow_col, 22, 6)
    draw_rect(x, y, w, h, bg_dark, 4)
    draw_rect(x, y, w, h, bg_glow, 4)
    draw_rect(x, y, 3, h, accent)
    draw_rect(x, y, w, 1, accent)
end

local function fade_alpha(age, life)
    if age < 0.25 then return age / 0.25 end
    if age > life - 0.6 then return math.max(0, (life - age) / 0.6) end
    return 1
end

local drags = {}
local function drag_state(name)
    local s = drags[name]
    if s == nil then
        s = { active = false, ox = 0, oy = 0, was_down = false }
        drags[name] = s
    end
    return s
end

local PANEL_W = 340
local CARD_H = 36
local CARD_GAP = 4
local LINE_H = CARD_H + CARD_GAP

local function mouse_pos()
    local ok, p = pcall(function() return ui.get_mouse_position() end)
    if ok and p ~= nil then
        return (p.x or 0), (p.y or 0)
    end
    return 0, 0
end

local function menu_open()
    local ok, alpha = pcall(function() return ui.get_alpha() end)
    if ok and type(alpha) == "number" then
        return alpha > 0
    end
    return false
end

local function lmb_down()
    local lmb_ok, lmb = pcall(function() return common.is_button_down(1) end)
    if not lmb_ok or lmb ~= true then return false end
    local rmb_ok, rmb = pcall(function() return common.is_button_down(2) end)
    if rmb_ok and rmb == true then return false end
    return true
end

local function in_rect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

local function panel_height()
    local visible = 0
    local now = globals.realtime
    local life = menu.hitlog_lifetime:get()
    for i = 1, #hitlog_history do
        if now - hitlog_history[i].time <= life then
            visible = visible + 1
        end
    end
    if visible == 0 then return CARD_H end
    return visible * (CARD_H + CARD_GAP)
end

local active_drag_owner = ""

local function handle_drag(name, x_slider, y_slider, w, h, hint_label)
    local x = x_slider:get()
    local y = y_slider:get()
    local state = drag_state(name)

    if not menu_open() then
        state.active = false
        state.was_down = false
        if active_drag_owner == name then active_drag_owner = "" end
        return
    end

    local mx, my = mouse_pos()
    local lmb = lmb_down()
    local hovering = in_rect(mx, my, x, y, w, h)
    local can_grab = active_drag_owner == "" or active_drag_owner == name

    if state.active then
        if lmb then
            x_slider:set(math.max(0, mx - state.ox))
            y_slider:set(math.max(0, my - state.oy))
        else
            state.active = false
            active_drag_owner = ""
        end
    elseif lmb and not state.was_down and hovering and can_grab then
        state.active = true
        state.ox = mx - x
        state.oy = my - y
        active_drag_owner = name
    end

    if (hovering and can_grab) or state.active then
        local handle_col = pack_color(120, 180, 255, 140)
        draw_rect(x - 2, y - 2, w + 4, 2, handle_col)
        draw_rect(x - 2, y + h, w + 4, 2, handle_col)
        draw_rect(x - 2, y - 2, 2, h + 4, handle_col)
        draw_rect(x + w, y - 2, 2, h + 4, handle_col)
        local hint = pack_color(255, 255, 255, 220)
        draw_text(hitlog_font_detail or 1, x, y - 13, hint, "drag " .. (hint_label or name))
    end

    state.was_down = lmb
end

local function build_preview_entries()
    local me = "user"
    local ok, n = pcall(function() return common.get_username() end)
    if ok and type(n) == "string" and n ~= "" then me = n end

    return {
        {
            kind = "hit",
            title = ("hit %s in Head for 100"):format(me),
            detail = "hp 0 · aimed Head · hc 94%% · bt 4t · tracked 2t",
            preview = true
        },
        {
            kind = "miss",
            title = ("miss %s"):format(me),
            detail = "spread · wanted Head · hc 76%% · bt 5t · tracked 3t",
            preview = true
        }
    }
end

local function hitlog_paint()
        if not menu.hitlog_enable:get() then return end
        if not menu.hitlog_screen:get() then return end

        local now = globals.realtime
        local life = menu.hitlog_lifetime:get()
        local x = menu.hitlog_offset_x:get()
        local y = menu.hitlog_offset_y:get()

        local display = hitlog_history
        local is_preview = false
        if menu_open() and #hitlog_history == 0 then
            display = build_preview_entries()
            is_preview = true
        end

        local h
        if is_preview then
            h = #display * (CARD_H + CARD_GAP)
        else
            h = panel_height()
        end

        handle_drag("hitlogs", menu.hitlog_offset_x, menu.hitlog_offset_y, PANEL_W, h, "hit logs")

        if #display == 0 then return end

        for i = 1, #display do
            local entry = display[i]
            local fade, age
            if entry.preview then
                fade = 1
                age = 0
            else
                age = now - entry.time
                fade = fade_alpha(age, life)
            end

            if entry.preview or age <= life then
                local alpha = math.floor(255 * fade)
                local row_y = y + (i - 1) * (CARD_H + CARD_GAP)

                local is_hit = entry.kind == "hit"
                local ar = is_hit and 90 or 220
                local ag = is_hit and 220 or 80
                local ab = is_hit and 120 or 90

                local bg_dark = pack_color(15, 15, 20, math.floor(220 * fade))
                local bg_glow = pack_color(ar, ag, ab, math.floor(28 * fade))
                local accent = pack_color(ar, ag, ab, alpha)
                local title_col = pack_color(245, 245, 250, alpha)
                local detail_col = pack_color(170, 170, 180, math.floor(alpha * 0.85))

                draw_rect(x, row_y, PANEL_W, CARD_H, bg_dark)
                draw_rect(x, row_y, PANEL_W, CARD_H, bg_glow)
                draw_rect(x, row_y, 3, CARD_H, accent)
                draw_rect(x, row_y, PANEL_W, 1, accent)
                draw_text(hitlog_font_title, x + 10, row_y + 4, title_col, entry.title or entry.text or "")
                if entry.detail then
                    draw_text(hitlog_font_detail, x + 10, row_y + 20, detail_col, entry.detail)
                end
            end
        end
end

local fps_smooth = 0
local fps_value = 0
local time_cache = { value = "00:00", next_update = 0 }
local ping_cache = { value = "0ms", next_update = 0 }

local function screen_size()
    local ok, s = pcall(function() return render.screen_size() end)
    if not ok or s == nil then return 1920, 1080 end
    return s.x or s[1] or 1920, s.y or s[2] or 1080
end

local function get_username()
    local ok, n = pcall(function() return common.get_username() end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return "user"
end

local function get_time()
    local now = globals.realtime
    if now < time_cache.next_update then return time_cache.value end
    local ok, t = pcall(function() return common.get_system_time() end)
    if ok and t then
        time_cache.value = ("%02d:%02d"):format(t.hours or 0, t.minutes or 0)
    end
    time_cache.next_update = now + 5
    return time_cache.value
end

local function get_ping()
    local now = globals.realtime
    if now < ping_cache.next_update then return ping_cache.value end
    local ok, ch = pcall(function() return utils.net_channel() end)
    if ok and ch and not ch.is_loopback and ch.avg_latency then
        local lat = ch.avg_latency[1] or 0
        ping_cache.value = math.max(0, math.floor(lat * 1000)) .. "ms"
    else
        ping_cache.value = "local"
    end
    ping_cache.next_update = now + 2
    return ping_cache.value
end

local function update_fps()
    if globals.absoluteframetime and globals.absoluteframetime > 0 then
        fps_smooth = 0.9 * fps_smooth + 0.1 * globals.absoluteframetime
        if fps_smooth > 0 then
            fps_value = math.floor(1 / fps_smooth)
        end
    end
end

local wm_font
pcall(function() wm_font = render.create_font("Verdana", 13, 600) end)
local hud_font
pcall(function() hud_font = render.create_font("Verdana", 12, 500) end)

local function multi_get(item)
    if item == nil then return nil end
    local ok, v = pcall(function() return item:get() end)
    if ok then return v end
    return nil
end

local function elem_active(name)
    local sel = multi_get(menu.watermark_elements)
    if type(sel) ~= "table" then
        return name == "Title" or name == "Username" or name == "Ping" or name == "Time" or name == "FPS"
    end
    for i = 1, #sel do if sel[i] == name then return true end end
    return false
end

local function draw_watermark()
    if not menu.watermark_enable:get() then return end

    update_fps()
    local parts = {}

    if elem_active("Title") then
        parts[#parts + 1] = "\a64DCFFFFantibliv\aDEFAULT"
    end
    if elem_active("Username") then
        parts[#parts + 1] = get_username()
    end
    if elem_active("Ping") then
        local p = get_ping()
        if p ~= "local" then
            parts[#parts + 1] = "\aA5A5B0FF" .. p .. "\aDEFAULT"
        end
    end
    if elem_active("FPS") then
        local fps = fps_value
        local col = "9AE6A4FF"
        if fps < 60 then col = "F7A26EFF" end
        if fps < 30 then col = "F5777EFF" end
        parts[#parts + 1] = "\a" .. col .. tostring(fps) .. "fps\aDEFAULT"
    end
    if elem_active("Time") then
        parts[#parts + 1] = "\aA5A5B0FF" .. get_time() .. "\aDEFAULT"
    end

    if #parts == 0 then return end

    local text = table.concat(parts, "  \aDEFAULT\aA5A5B055\xe2\x80\xa2\aDEFAULT  ")
    local m_ok, m_w = pcall(function() return render.measure_text(wm_font or 1, "", text) end)
    local text_w = (m_ok and m_w and m_w.x) or (#text * 7)
    local pad_x = 12
    local h = 24
    local w = text_w + pad_x * 2

    local x = menu.watermark_offset_x:get()
    local y = menu.watermark_offset_y:get()

    local bg_dark = pack_color(12, 12, 17, 235)
    local shadow_col = pack_color(0, 0, 0, 100)
    local accent_left = pack_color(100, 220, 255, 255)
    local accent_right = pack_color(120, 140, 255, 255)
    local text_col = pack_color(245, 245, 250, 255)

    pcall(render.shadow, vec2(x - 4, y - 2), vec2(x + w + 4, y + h + 4), shadow_col, 22, 0, 6)
    pcall(render.rect, vec2(x, y), vec2(x + w, y + h), bg_dark, 4)
    pcall(render.gradient,
        vec2(x, y), vec2(x + w, y + 2),
        accent_left, accent_right, accent_left, accent_right)
    pcall(render.text, wm_font or 1, vec2(x + pad_x, y + 5), text_col, "", text)
    handle_drag("watermark", menu.watermark_offset_x, menu.watermark_offset_y, w, h, "watermark")
end

local function draw_hitmarker()
    if not menu.hitmarker_enable:get() then return end
    local age = globals.realtime - hitmarker.time
    if age > 0.5 then return end

    local fade = math.max(0, 1 - age * 2)
    local sw, sh = screen_size()
    local cx, cy = sw * 0.5, sh * 0.5
    local sz = menu.hitmarker_size:get()
    local gap = 3

    local col
    if menu.hitmarker_lethal:get() and hitmarker.lethal then
        col = pack_color(255, 80, 80, math.floor(255 * fade))
    else
        col = pack_color(255, 255, 255, math.floor(255 * fade))
    end

    draw_line(cx - sz, cy - sz, cx - gap, cy - gap, col)
    draw_line(cx + sz, cy - sz, cx + gap, cy - gap, col)
    draw_line(cx - sz, cy + sz, cx - gap, cy + gap, col)
    draw_line(cx + sz, cy + sz, cx + gap, cy + gap, col)
end

local paint_err_seen = {}

local function safe_section(name, fn)
    local ok, err = pcall(fn)
    if not ok and not paint_err_seen[name] then
        paint_err_seen[name] = true
        print("[antibliv.aa] " .. name .. " error: " .. tostring(err))
    end
end

local function hsv_to_rgb(h, s, v)
    local i = math.floor(h * 6)
    local f = h * 6 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    local r, g, b
    local m = i % 6
    if m == 0 then r, g, b = v, t, p
    elseif m == 1 then r, g, b = q, v, p
    elseif m == 2 then r, g, b = p, v, t
    elseif m == 3 then r, g, b = p, q, v
    elseif m == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end
    return math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)
end

local logo_font
pcall(function() logo_font = render.create_font("Verdana", 24, 800) end)
if logo_font == nil then logo_font = 1 end

local vp_ind_font, vp_vel_font, vp_static_font, vp_dmg_font
pcall(function() vp_ind_font = render.create_font("Verdana", 13, 700) end)
pcall(function() vp_vel_font = render.create_font("Verdana", 11, 600) end)
pcall(function() vp_static_font = render.create_font("Verdana", 16, 700) end)
pcall(function() vp_dmg_font = render.create_font("Verdana", 12, 600) end)
if vp_ind_font == nil then vp_ind_font = 1 end
if vp_vel_font == nil then vp_vel_font = 1 end
if vp_static_font == nil then vp_static_font = 1 end
if vp_dmg_font == nil then vp_dmg_font = 1 end

local function get_player_speed(lp)
    local vel = lp.m_vecVelocity
    if vel == nil then return 0 end
    local x, y = vel.x or 0, vel.y or 0
    return math.sqrt(x * x + y * y)
end

local Z = {
    cPanelBg = pack_color(15, 15, 20, 200),
    cVel = pack_color(245, 130, 130, 255),
    cDmg = pack_color(120, 180, 255, 255),
    cBlue = pack_color(120, 180, 255, 255),
    cGreen = pack_color(120, 220, 150, 255),
    cYellow = pack_color(245, 200, 100, 255),
    cRed = pack_color(245, 130, 130, 255),
    cPurple = pack_color(255, 100, 220, 255),
    cLogoShadow = pack_color(0, 0, 0, 150),
    cLogoWhite = pack_color(255, 255, 255, 255),
    screen = { w = 1920, h = 1080, next_update = 0 },
    measure = {},
    velocity = { text = "", value = -1, next_update = 0 },
    dmg = { text = "", value = -1, next_update = 0 },
    indRows = {},
    refsMinDmg = nil,
    logo = nil,
    cadLastTick = 0,
    nfdLastTick = 0
}

pcall(function() Z.refsMinDmg = ui.find("Aimbot", "Ragebot", "Aimbot", "Minimum Damage") end)

local function cached_screen_size()
    local s = Z.screen
    local now = globals.realtime
    if now >= s.next_update then
        local ok, sz = pcall(function() return render.screen_size() end)
        if ok and sz then
            s.w = sz.x or sz[1] or 1920
            s.h = sz.y or sz[2] or 1080
        end
        s.next_update = now + 1
    end
    return s.w, s.h
end

local function cached_measure(font, text)
    local key = tostring(font) .. "\0" .. text
    local hit = Z.measure[key]
    if hit then return hit[1], hit[2] end
    local mw, mh = measure(font, text)
    Z.measure[key] = { mw, mh }
    return mw, mh
end
local function draw_velocity_warning()
    if not menu.master:get() or not menu.vp_velocity:get() then return end
    local lp = entity.get_local_player()
    if lp == nil then return end
    local alive_ok, alive = pcall(function() return lp:is_alive() end)
    if not alive_ok or not alive then return end

    local flags = lp.m_fFlags or 0
    if bit.band(flags, 1) ~= 0 then return end

    local now = globals.realtime
    local speed = get_player_speed(lp)
    local rounded = math.floor(speed)
    if now >= Z.velocity.next_update or rounded ~= Z.velocity.value then
        Z.velocity.value = rounded
        Z.velocity.text = "velocity " .. rounded
        Z.velocity.next_update = now + 0.05
    end

    local sw, sh = cached_screen_size()
    local cx = sw * 0.5
    local cy = sh * 0.5 + 60

    local mw, mh = cached_measure(vp_vel_font, Z.velocity.text)
    local x = cx - mw * 0.5

    draw_rect(x - 6, cy - 2, mw + 12, mh + 4, Z.cPanelBg)
    draw_text(vp_vel_font, x, cy, Z.cVel, Z.velocity.text)
end

-- Z.indRows already inited above
local function draw_indicators()
    if not menu.master:get() or not menu.vp_indicators:get() then return end
    local lp = entity.get_local_player()
    if lp == nil then return end
    local alive_ok, alive = pcall(function() return lp:is_alive() end)
    if not alive_ok or not alive then return end

    local sw, sh = cached_screen_size()
    local cx = sw * 0.5
    local cy = sh * 0.5
    local offset = menu.vp_ind_offset:get()

    local n = 0
    n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
    Z.indRows[n].text = "ANTIBLIV"; Z.indRows[n].col = Z.cBlue

    local on_key = state_menu.OnKey
    if on_key and on_key.enable then
        local ok, v = pcall(function() return on_key.enable:get() end)
        if ok and v then
            n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
            Z.indRows[n].text = "ON KEY"; Z.indRows[n].col = Z.cGreen
        end
    end

    local fd_ok, fd = pcall(function() return refs.fake_duck:get() end)
    if fd_ok and fd then
        n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
        Z.indRows[n].text = "DUCK"; Z.indRows[n].col = Z.cYellow
    end

    local sw_ok, sw_val = pcall(function() return refs.slow_walk:get() end)
    if sw_ok and sw_val then
        n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
        Z.indRows[n].text = "SLOW"; Z.indRows[n].col = Z.cYellow
    end

    if menu.defensive_enable:get() then
        n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
        Z.indRows[n].text = "DEF"; Z.indRows[n].col = Z.cRed
    end

    if menu.nade_throw and menu.nade_throw:get() and nade_state and nade_state.preparing then
        n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
        Z.indRows[n].text = "NADE"; Z.indRows[n].col = Z.cGreen
    end

    if menu.air_lag and menu.air_lag:get() then
        local flags = lp.m_fFlags or 0
        if bit.band(flags, 1) == 0 then
            n = n + 1; Z.indRows[n] = Z.indRows[n] or {}
            Z.indRows[n].text = "AIR LAG"; Z.indRows[n].col = Z.cPurple
        end
    end

    local y = cy + offset
    for i = 1, n do
        local r = Z.indRows[i]
        local mw, mh = cached_measure(vp_ind_font, r.text)
        draw_text(vp_ind_font, cx - mw * 0.5, y, r.col, r.text)
        y = y + mh + 1
    end
end

-- Z.dmg already inited above
local function draw_damage_indicator()
    if not menu.master:get() or not menu.vp_damage_ind:get() then return end
    if Z.refsMinDmg == nil then return end
    local dmg = 0
    local g_ok, v = pcall(function() return Z.refsMinDmg:get() end)
    if g_ok and type(v) == "number" then dmg = v end
    if dmg <= 0 then return end

    local now = globals.realtime
    local rounded = math.floor(dmg)
    if now >= Z.dmg.next_update or rounded ~= Z.dmg.value then
        Z.dmg.value = rounded
        Z.dmg.text = "DMG " .. rounded
        Z.dmg.next_update = now + 0.1
    end

    local sw, sh = cached_screen_size()
    local cx = sw * 0.5
    local cy = sh * 0.5
    local offset = menu.vp_damage_offset:get()

    local mw, mh = cached_measure(vp_dmg_font, Z.dmg.text)
    local x = cx - mw * 0.5
    local y = cy - offset - mh

    draw_rect(x - 4, y - 1, mw + 8, mh + 2, Z.cPanelBg)
    draw_text(vp_dmg_font, x, y, Z.cDmg, Z.dmg.text)
end

Z.logoText = "ANTIBLIV.AA"
Z.logoLen = #Z.logoText
Z.logoInvLen = 1 / Z.logoLen
Z.logoChars = {}
for i = 1, Z.logoLen do Z.logoChars[i] = Z.logoText:sub(i, i) end
Z.logo = {
    colored = Z.logoText, phase_step = -1,
    tw = Z.logoLen * 14, th = 24, measured = false
}

local function draw_logo()
    if not menu.master:get() then return end

    local sw, sh = cached_screen_size()
    if not Z.logo.measured then
        local m_ok, m_w = pcall(function() return render.measure_text(logo_font, "", Z.logoText) end)
        if m_ok and m_w then
            Z.logo.tw = m_w.x or Z.logo.tw
            Z.logo.th = m_w.y or Z.logo.th
        end
        Z.logo.measured = true
    end

    local phase_step = math.floor(globals.realtime * 14) % 1400
    if phase_step ~= Z.logo.phase_step then
        Z.logo.phase_step = phase_step
        local phase = phase_step * 0.001
        local parts = {}
        for i = 1, Z.logoLen do
            local hue = (phase + (i - 1) * Z.logoInvLen * 0.45) % 1
            local r, g, b = hsv_to_rgb(hue, 0.75, 1)
            parts[i] = string.format("\a%02X%02X%02XFF%s", r, g, b, Z.logoChars[i])
        end
        parts[Z.logoLen + 1] = "\aDEFAULT"
        Z.logo.colored = table.concat(parts)
    end

    local tw = Z.logo.tw
    local th = Z.logo.th
    local x = sw * 0.5 - tw * 0.5
    local y = sh - 70

    pcall(render.shadow, vec2(x - 10, y - 6), vec2(x + tw + 10, y + th + 6), Z.cLogoShadow, 26, 0, 8)
    pcall(render.text, logo_font, vec2(x, y), Z.cLogoWhite, "", Z.logo.colored)
end

local first_paint_logged = false
local last_paint_time = 0

local function main_paint()
    if globals.realtime == last_paint_time then return end
    last_paint_time = globals.realtime

    if not first_paint_logged then
        first_paint_logged = true
    end
    safe_section("logo", draw_logo)
    safe_section("hitlog", hitlog_paint)
    safe_section("watermark", draw_watermark)
    safe_section("hitmarker", draw_hitmarker)
    safe_section("velocity", draw_velocity_warning)
    safe_section("indicators", draw_indicators)
    safe_section("damage_ind", draw_damage_indicator)
end

local hooks_ok = 0
pcall(function() events.draw:set(main_paint); hooks_ok = hooks_ok + 1 end)
pcall(function() events.paint:set(main_paint); hooks_ok = hooks_ok + 1 end)
pcall(function() events.render:set(main_paint); hooks_ok = hooks_ok + 1 end)

local nade_classes = {
    ["CHEGrenade"] = true,
    ["CSmokeGrenade"] = true,
    ["CFlashbang"] = true,
    ["CMolotovGrenade"] = true,
    ["CIncendiaryGrenade"] = true,
    ["CDecoyGrenade"] = true,
    ["CBaseCSGrenade"] = true
}

local function get_player_weapon(player)
    local ok, w = pcall(function() return player:get_weapon() end)
    if ok and w then return w end
    ok, w = pcall(function() return entity.get_player_weapon(player) end)
    if ok and w then return w end
    return nil
end

local function get_class_name(ent)
    local ok, n = pcall(function() return ent:get_class_name() end)
    if ok and type(n) == "string" then return n end
    ok, n = pcall(function() return entity.get_classname(ent) end)
    if ok and type(n) == "string" then return n end
    return ""
end

local function safe_prop(ent, name)
    local ok, v = pcall(function() return ent[name] end)
    if ok then return v end
    return nil
end

local function is_preparing_grenade()
    if not menu.master:get() then return false end
    if not menu.nade_throw:get() then return false end

    local lp = entity.get_local_player()
    if lp == nil then return false end

    local alive_ok, alive = pcall(function() return lp:is_alive() end)
    if not alive_ok or not alive then return false end

    local weapon = get_player_weapon(lp)
    if weapon == nil then return false end

    local class = get_class_name(weapon)
    if not nade_classes[class] then return false end

    local pin_pulled = safe_prop(weapon, "m_bPinPulled")
    local throw_time = safe_prop(weapon, "m_fThrowTime") or 0

    return pin_pulled == true or (throw_time and throw_time > 0)
end

add_createmove("nade", function()
    nade_state.preparing = is_preparing_grenade()
end)

local refs_fakelag_limit
pcall(function() refs_fakelag_limit = ui.find("Aimbot", "Anti Aim", "Fake Lag", "Limit") end)

local air_lag_active = false
local function reset_air_lag()
    if not air_lag_active then return end
    if refs_fakelag_limit then pcall(function() refs_fakelag_limit:override() end) end
    if refs.fake_duck then pcall(function() refs.fake_duck:override() end) end
    air_lag_active = false
end

local function safe_read(ent, prop)
    local ok, v = pcall(function() return ent[prop] end)
    if ok then return v end
    return nil
end

add_createmove("air_lag", function()
    if not menu.master:get() or not menu.air_lag:get() then
        reset_air_lag()
        return
    end
    local lp = entity.get_local_player()
    if lp == nil then reset_air_lag(); return end
    local alive_ok, alive = pcall(function() return lp:is_alive() end)
    if not alive_ok or not alive then reset_air_lag(); return end

    local flags = safe_read(lp, "m_fFlags") or 0
    local on_ground = bit.band(flags, 1) == 1
    local vel = safe_read(lp, "m_vecVelocity")
    local vx = vel and safe_read(vel, "x") or 0
    local vy = vel and safe_read(vel, "y") or 0
    local vz = vel and safe_read(vel, "z") or 0
    local speed_sq = vx * vx + vy * vy + vz * vz

    if on_ground or speed_sq < 100 * 100 then
        reset_air_lag()
        return
    end

    local ticks = math.floor(menu.air_lag_ticks:get())
    local pulse = math.max(1, math.floor(menu.air_lag_pulse:get()))

    if refs_fakelag_limit then
        pcall(function() refs_fakelag_limit:override(ticks) end)
    end
    if refs.fake_duck then
        pcall(function() refs.fake_duck:override(globals.tickcount % pulse == 0) end)
    end
    air_lag_active = true
end)

local cvar_cache = {}
local function get_cvar(name)
    if cvar_cache[name] ~= nil then
        if cvar_cache[name] == false then return nil end
        return cvar_cache[name]
    end
    local ok, ref = pcall(function() return cvar[name] end)
    if ok and ref ~= nil then
        cvar_cache[name] = ref
        return ref
    end
    cvar_cache[name] = false
    return nil
end

local function set_cvar_float(name, value, bypass)
    local c = get_cvar(name)
    if c == nil then return end
    if bypass == nil then bypass = true end
    local ok = pcall(function() c:float(value, bypass) end)
    if not ok then pcall(function() c:float(value) end) end
    if not ok then pcall(function() c:set_float(value) end) end
end

local function set_cvar_int(name, value, bypass)
    local c = get_cvar(name)
    if c == nil then return end
    if bypass == nil then bypass = true end
    local ok = pcall(function() c:int(value, bypass) end)
    if not ok then pcall(function() c:int(value) end) end
    if not ok then pcall(function() c:set_int(value) end) end
end

local aspect_active = false
local viewmodel_active = false

add_createmove("aspect_ratio", function()
    local want_on = menu.master:get() and menu.vp_aspect:get()
    if want_on then
        local v = menu.vp_aspect_value:get() / 100.0
        set_cvar_float("r_aspectratio", v, true)
        aspect_active = true
    elseif aspect_active then
        set_cvar_float("r_aspectratio", 0, false)
        aspect_active = false
    end
end)

add_createmove("viewmodel", function()
    local want_on = menu.master:get() and menu.vp_viewmodel:get()
    if want_on then
        set_cvar_float("viewmodel_fov", menu.vp_vm_fov:get(), true)
        set_cvar_float("viewmodel_offset_x", menu.vp_vm_x:get(), true)
        set_cvar_float("viewmodel_offset_y", menu.vp_vm_y:get(), true)
        set_cvar_float("viewmodel_offset_z", menu.vp_vm_z:get(), true)
        viewmodel_active = true
    elseif viewmodel_active then
        set_cvar_float("viewmodel_fov", 68, false)
        set_cvar_float("viewmodel_offset_x", 2.5, false)
        set_cvar_float("viewmodel_offset_y", 0, false)
        set_cvar_float("viewmodel_offset_z", -1.5, false)
        viewmodel_active = false
    end
end)

local function normalize_yaw_value(y)
    while y > 180 do y = y - 360 end
    while y < -180 do y = y + 360 end
    return y
end

add_createmove("fast_ladder", function(cmd)
    if not menu.master:get() or not menu.fast_ladder:get() then return end
    if cmd == nil then return end
    local lp = entity.get_local_player()
    if lp == nil then return end
    local mt = safe_read(lp, "m_MoveType")
    if mt ~= 9 then return end

    pcall(function()
        cmd.view_angles.z = 0
        if cmd.forwardmove > 0 then
            cmd.view_angles.x = 89
            cmd.in_moveright = 1
            cmd.in_moveleft = 0
            cmd.in_forward = 0
            cmd.in_back = 1
            if cmd.sidemove == 0 then
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 90)
            elseif cmd.sidemove < 0 then
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 150)
            else
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 30)
            end
        elseif cmd.forwardmove < 0 then
            cmd.view_angles.x = 89
            cmd.in_moveleft = 1
            cmd.in_moveright = 0
            cmd.in_forward = 1
            cmd.in_back = 0
            if cmd.sidemove == 0 then
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 90)
            elseif cmd.sidemove > 0 then
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 150)
            else
                cmd.view_angles.y = normalize_yaw_value(cmd.view_angles.y + 30)
            end
        end
    end)
end)

add_createmove("edge_stop", function(cmd)
    if not menu.master:get() or not menu.edge_stop:get() then return end
    if cmd == nil then return end
    local lp = entity.get_local_player()
    if lp == nil then return end

    pcall(function()
        local sim = lp:simulate_movement()
        if sim == nil then return end
        sim:think(5)
        if sim.velocity and sim.velocity.z and sim.velocity.z < 0 then
            cmd.block_movement = 2
        end
    end)
end)

-- Z.cadLastTick already inited above
add_createmove("collision_air_duck", function(cmd)
    if not menu.master:get() or not menu.collision_air_duck:get() then return end
    if cmd == nil then return end
    if globals.tickcount - Z.cadLastTick < 2 then return end
    Z.cadLastTick = globals.tickcount
    local lp = entity.get_local_player()
    if lp == nil then return end

    local flags = safe_read(lp, "m_fFlags") or 0
    if bit.band(flags, 1) ~= 0 then return end
    if cmd.in_duck and cmd.in_duck == true then return end

    pcall(function()
        local hit_no_duck = false
        local sim1 = lp:simulate_movement()
        if sim1 == nil then return end
        cmd.in_duck = false
        sim1:think(1)
        hit_no_duck = bit.band(sim1.flags or 0, 1) == 0 and sim1.did_hit_collision

        local sim2 = lp:simulate_movement()
        if sim2 == nil then return end
        cmd.in_duck = true
        sim2:think(1)
        local hit_with_duck = bit.band(sim2.flags or 0, 1) == 0 and sim2.did_hit_collision

        if hit_no_duck and not hit_with_duck then
            cmd.in_duck = true
        else
            cmd.in_duck = false
        end
    end)
end)

local nfd_state = false
local function nfd_trace_ground(player, dist)
    local origin = safe_read(player, "m_vecOrigin")
    if origin == nil then return false end
    for ang = 0, math.pi * 2, math.pi * 2 / 8 do
        local dx = math.sin(ang) * 10
        local dy = math.cos(ang) * 10
        local from = vector(origin.x + dx, origin.y + dy, origin.z)
        local to = vector(from.x, from.y, from.z - dist)
        local ok, tr = pcall(function() return utils.trace_line(from, to, player) end)
        if ok and tr and tr.fraction and tr.fraction ~= 1 then return true end
    end
    return false
end

-- Z.nfdLastTick already inited above
add_createmove("no_fall_damage", function(cmd)
    if not menu.master:get() or not menu.no_fall_damage:get() then return end
    if cmd == nil then return end
    local lp = entity.get_local_player()
    if lp == nil then return end

    local vel = safe_read(lp, "m_vecVelocity")
    local vz = vel and safe_read(vel, "z") or 0
    if vz >= -500 then nfd_state = false; return end

    if globals.tickcount - Z.nfdLastTick < 2 then
        cmd.in_duck = nfd_state
        return
    end
    Z.nfdLastTick = globals.tickcount

    pcall(function()
        if nfd_trace_ground(lp, 15) then
            nfd_state = false
        elseif nfd_trace_ground(lp, 75) then
            nfd_state = true
        end
        cmd.in_duck = nfd_state
    end)
end)

add_createmove("super_toss", function(cmd)
    if not menu.master:get() or not menu.super_toss:get() then return end
    if cmd == nil then return end
    local lp = entity.get_local_player()
    if lp == nil then return end
    local weapon = get_player_weapon(lp)
    if weapon == nil then return end
    local class = get_class_name(weapon)
    if not nade_classes[class] then return end

    local pin_pulled = safe_prop(weapon, "m_bPinPulled")
    if not pin_pulled then return end

    pcall(function()
        if cmd.buttons then
            cmd.buttons = bit.bor(cmd.buttons, 1)
        end
    end)
end)

local refs_force_shoot, refs_auto_fire, refs_force_baim
pcall(function() refs_force_shoot = ui.find("Aimbot", "Ragebot", "Aimbot", "Force Shoot") end)
pcall(function() refs_auto_fire = ui.find("Aimbot", "Ragebot", "Aimbot", "Auto Fire") end)
pcall(function() refs_force_baim = ui.find("Aimbot", "Ragebot", "Aimbot", "Force Body Aim") end)

local ap_state = { active = false, last_visible = {} }

local function vec_length_2d(v)
    local x, y = v.x or 0, v.y or 0
    return math.sqrt(x * x + y * y)
end

add_createmove("auto_predict", function(cmd)
    local want = menu.master:get() and menu.auto_predict:get()
    if not want then
        if ap_state.active then
            if refs_force_shoot then pcall(function() refs_force_shoot:override() end) end
            if refs_auto_fire then pcall(function() refs_auto_fire:override() end) end
            ap_state.active = false
        end
        return
    end

    local me = entity.get_local_player()
    if me == nil then return end
    local alive_ok, alive = pcall(function() return me:is_alive() end)
    if not alive_ok or not alive then return end

    local my_vel = safe_read(me, "m_vecVelocity")
    if my_vel then
        local my_speed = vec_length_2d(my_vel)
        if my_speed > menu.auto_predict_speed:get() then
            if ap_state.active and refs_force_shoot then pcall(function() refs_force_shoot:override() end) end
            ap_state.active = false
            return
        end
    end

    local my_flags = safe_read(me, "m_fFlags") or 0
    if bit.band(my_flags, 1) == 0 then
        if ap_state.active and refs_force_shoot then pcall(function() refs_force_shoot:override() end) end
        ap_state.active = false
        return
    end

    local my_eye_ok, my_eye = pcall(function() return me:get_eye_position() end)
    if not my_eye_ok or my_eye == nil then return end

    local players_ok, players = pcall(function() return entity.get_players(true) end)
    if not players_ok or type(players) ~= "table" then return end

    local max_dist = menu.auto_predict_max_dist:get()
    local min_approach = menu.auto_predict_min_approach:get()

    local trigger = false

    for i = 1, #players do
        local p = players[i]
        if p ~= me then
            local en_alive_ok, en_alive = pcall(function() return p:is_alive() end)
            local en_team_ok, is_enemy = pcall(function() return p:is_enemy() end)
            if en_alive_ok and en_alive and en_team_ok and is_enemy then
                local en_origin_ok, en_origin = pcall(function() return p.m_vecOrigin end)
                if en_origin_ok and en_origin then
                    local dx = (en_origin.x or 0) - (my_eye.x or 0)
                    local dy = (en_origin.y or 0) - (my_eye.y or 0)
                    local dz = (en_origin.z or 0) - (my_eye.z or 0)
                    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)

                    if dist <= max_dist then
                        local en_vel_ok, en_vel = pcall(function() return p.m_vecVelocity end)
                        if en_vel_ok and en_vel then
                            local inv = 1 / math.max(1, dist)
                            local nx, ny, nz = dx * inv, dy * inv, dz * inv
                            local vx = en_vel.x or 0
                            local vy = en_vel.y or 0
                            local vz = en_vel.z or 0
                            local approach = -(vx * nx + vy * ny + vz * nz)
                            if approach >= min_approach then
                                local idx_ok, en_idx = pcall(function()
                                    return p.index or (p.get_index and p:get_index())
                                end)
                                local key = idx_ok and en_idx or i
                                local was_visible = ap_state.last_visible[key]

                                local hb_ok, hb_pos = pcall(function() return p:get_hitbox_position(0) end)
                                if hb_ok and hb_pos then
                                    local tr_ok, tr_player = pcall(function()
                                        return utils.trace_line(my_eye, hb_pos, me)
                                    end)
                                    local visible = tr_ok and tr_player and tr_player.fraction and tr_player.fraction > 0.97
                                    ap_state.last_visible[key] = visible
                                    if visible and not was_visible then
                                        trigger = true
                                        break
                                    elseif visible then
                                        trigger = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if trigger then
        if refs_force_shoot then pcall(function() refs_force_shoot:override(true) end) end
        if refs_auto_fire then pcall(function() refs_auto_fire:override(true) end) end
        if cmd then pcall(function() cmd.buttons = bit.bor(cmd.buttons or 0, 1) end) end
        ap_state.active = true
    else
        if ap_state.active then
            if refs_force_shoot then pcall(function() refs_force_shoot:override() end) end
            if refs_auto_fire then pcall(function() refs_auto_fire:override() end) end
            ap_state.active = false
        end
    end
end)

local CLANTAG_WORD = "Antibliv.AA"
local clantag_frames = {}
do
    for i = 0, #CLANTAG_WORD do
        clantag_frames[#clantag_frames + 1] = CLANTAG_WORD:sub(1, i)
    end
    for _ = 1, 6 do
        clantag_frames[#clantag_frames + 1] = CLANTAG_WORD
    end
    for i = #CLANTAG_WORD - 1, 0, -1 do
        clantag_frames[#clantag_frames + 1] = CLANTAG_WORD:sub(1, i)
    end
    for _ = 1, 3 do
        clantag_frames[#clantag_frames + 1] = ""
    end
end

local clantag_state = { active = false, last_idx = -1 }

local function set_clantag(text)
    local ok = pcall(function() common.set_clan_tag(text) end)
    if not ok then pcall(function() cvar.cl_clanid:string(text, true) end) end
end

local refs_nl_clantag
pcall(function() refs_nl_clantag = ui.find("Miscellaneous", "Main", "In-Game", "Clan Tag") end)

local function clantag_tick()
    if not menu.master:get() or not menu.clantag:get() then
        if clantag_state.active then
            set_clantag("")
            clantag_state.active = false
            clantag_state.last_idx = -1
            if refs_nl_clantag then pcall(function() refs_nl_clantag:override() end) end
        end
        return
    end

    if refs_nl_clantag then pcall(function() refs_nl_clantag:override(nil) end) end

    local idx = math.floor(globals.curtime * 4) % #clantag_frames + 1
    if idx ~= clantag_state.last_idx then
        clantag_state.last_idx = idx
        set_clantag(clantag_frames[idx] or "")
        clantag_state.active = true
    end
end

pcall(function() events.net_update_end:set(clantag_tick) end)

local trashtalk_phrases = {
    "1 tap by antibliv",
    "ez clap",
    "gg ez",
    "subscribe antibliv.aa",
    "u got rolled",
    "next pls",
    "antibliv goes brrr"
}

pcall(function()
    events.player_death:set(function(e)
        if not menu.master:get() or not menu.trashtalk:get() then return end
        local ok, lp = pcall(function() return entity.get_local_player() end)
        if not ok or lp == nil then return end
        local attacker_idx
        pcall(function() attacker_idx = entity.get_player_for_user_id(e.attacker) end)
        if attacker_idx == nil then return end
        local same
        pcall(function() same = attacker_idx == lp end)
        if not same then return end
        local victim_idx
        pcall(function() victim_idx = entity.get_player_for_user_id(e.userid) end)
        if victim_idx == nil or victim_idx == lp then return end

        local phrase = trashtalk_phrases[math.random(1, #trashtalk_phrases)]
        local exec_ok = pcall(function() cheat.exec("say " .. phrase) end)
        if not exec_ok then pcall(function() client.exec("say " .. phrase) end) end
    end)
end)

local refs_doubletap, refs_hideshots, refs_quickpeek
pcall(function()
    refs_doubletap = ui.find("Aimbot", "Ragebot", "Exploits", "Double Tap")
end)
pcall(function()
    refs_hideshots = ui.find("Aimbot", "Ragebot", "Exploits", "Hide Shots")
end)
pcall(function()
    refs_quickpeek = ui.find("Aimbot", "Ragebot", "Exploits", "Quick Peek Assist")
end)

local nade_force_off_targets = {}
do
    if refs_doubletap then nade_force_off_targets[#nade_force_off_targets + 1] = refs_doubletap end
    if refs_hideshots then nade_force_off_targets[#nade_force_off_targets + 1] = refs_hideshots end
    if refs_quickpeek then nade_force_off_targets[#nade_force_off_targets + 1] = refs_quickpeek end
end

local function apply_nade_throw_overrides()
    if not nade_state.preparing then
        for i = 1, #nade_force_off_targets do
            pcall(function() nade_force_off_targets[i]:override() end)
        end
        return
    end
    refs.hidden_yaw:override()
    refs.pitch:override()
    refs.yaw_modifier:override("Disabled")
    refs.yaw_modifier_offset:override(0)
    for i = 1, #nade_force_off_targets do
        pcall(function() nade_force_off_targets[i]:override(false) end)
    end
end

events.shutdown:set(function()
    reset_overrides()
end)
