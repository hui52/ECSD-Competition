-- =========================================================
-- 主站侧 (STM32 旁边) AIR780EPM  main.lua
-- 版本: 2.0.0
--
-- 双 MQTT 架构:
--   [1] broker.emqx.io  -- 与边缘端 Air780E 业务数据互通 (下发指令 / 收波形/结果)
--   [2] ThingsCloud     -- 只上报关键数据 (通道厚度)
--
-- 新增指令 (STM32 -> UART):
--   upload:<ch>:<value>\r\n     -- 上传第 ch 通道厚度 value 到 ThingsCloud
--                                  例: "upload:3:12.34"
-- =========================================================
PROJECT = "stm32_bridge"
VERSION = "2.0.0"

local sys = require("sys")

-- ================= [1] EMQX (业务) 配置 =================
local EMQX_HOST   = "broker.emqx.io"
local EMQX_PORT   = 1883
local EMQX_USER   = "user"
local EMQX_PASS   = "password"
local DEVICE_ID   = "fpga_001"   -- 必须和边缘端一致

local EMQX_TOPIC_PUB_CMD    = "fpga/" .. DEVICE_ID .. "/down"
local EMQX_TOPIC_SUB_DATA   = "fpga/" .. DEVICE_ID .. "/data"
local EMQX_TOPIC_SUB_RESULT = "fpga/" .. DEVICE_ID .. "/result"
local EMQX_TOPIC_SUB_STATUS = "fpga/" .. DEVICE_ID .. "/status"

-- ================= [2] ThingsCloud (上报) 配置 =================
local TC_HOST      = "sh-5-mqtt.iot-api.com"
local TC_PORT      = 1883
local TC_CLIENT_ID = "stm32_ut_monitor"
local TC_USER      = "td3c972aonhzq7wx"
local TC_PASS      = "K1jqnc8Z8g"
local TC_TOPIC_PUB = "attributes"    -- ThingsCloud 属性上报 topic

-- ================= UART 配置 =================
local UART_ID     = 2
local UART_BAUD   = 115200

-- 两个 MQTT client
local mqtt_emqx = nil
local mqtt_tc   = nil

-- =========================================================
-- 工具: 发帧给 STM32
-- =========================================================
local function send_data_frame(binary)
    uart.write(UART_ID, "+DATA," .. tostring(#binary) .. ",")
    uart.write(UART_ID, binary)
    uart.write(UART_ID, "\r\n")
end

local function send_result_frame(text)
    uart.write(UART_ID, "+RESULT:" .. text .. "\r\n")
end

local function send_status_frame(text)
    uart.write(UART_ID, "+STATUS:" .. text .. "\r\n")
end

local function send_upload_ack(ok, ch)
    if ok then
        uart.write(UART_ID, "+UPLOAD:OK:" .. tostring(ch) .. "\r\n")
    else
        uart.write(UART_ID, "+UPLOAD:FAIL:" .. tostring(ch) .. "\r\n")
    end
end

-- =========================================================
-- 处理 STM32 上传指令: "upload:<ch>:<value>"
-- 转成 ThingsCloud 属性上报 JSON: {"P<ch>": <value>}
-- =========================================================
local function handle_upload_cmd(payload)
    -- payload 例: "3:12.34"
    local ch_str, val_str = payload:match("^(%d+):([%d%.]+)$")
    if not ch_str or not val_str then
        log.warn("upload", "bad format: " .. payload)
        send_upload_ack(false, 0)
        return
    end

    local ch  = tonumber(ch_str)
    local val = tonumber(val_str)
    if not ch or not val or ch < 1 or ch > 12 then
        log.warn("upload", "invalid ch or value")
        send_upload_ack(false, ch or 0)
        return
    end

    if not mqtt_tc or not mqtt_tc:ready() then
        log.warn("upload", "ThingsCloud not ready")
        send_upload_ack(false, ch)
        return
    end

    -- ThingsCloud 属性上报 payload: {"P3": 12.34}
    local json = string.format('{"P%d":%s}', ch, val_str)
    mqtt_tc:publish(TC_TOPIC_PUB, json, 1)
    log.info("upload", "to ThingsCloud: " .. json)
    send_upload_ack(true, ch)
end

-- =========================================================
-- 处理 STM32 批量上传指令: "upload_all:v1,v2,v3,...,v12"
-- 每个 vN 是 "12.34" 数字, 或 "nan" 表示该通道无数据 (跳过)
-- 合成单条 JSON 一次上报 ThingsCloud: {"P1":v1,"P2":v2,...}
-- =========================================================
local function handle_upload_all_cmd(payload)
    if not payload or #payload == 0 then
        log.warn("upload_all", "empty payload")
        send_upload_ack(false, 0)
        return
    end

    -- 按逗号切片, 最多取 12 个
    local vals = {}
    local idx = 1
    for tok in string.gmatch(payload, "([^,]+)") do
        vals[idx] = tok:gsub("^%s*(.-)%s*$", "%1")
        idx = idx + 1
        if idx > 12 then break end
    end

    if #vals == 0 then
        log.warn("upload_all", "no fields: " .. payload)
        send_upload_ack(false, 0)
        return
    end

    if not mqtt_tc or not mqtt_tc:ready() then
        log.warn("upload_all", "ThingsCloud not ready")
        send_upload_ack(false, 0)
        return
    end

    -- 构造 JSON: 仅包含有效数字通道
    local parts = {}
    local valid = 0
    for i = 1, #vals do
        local v = vals[i]
        if v ~= "nan" and v ~= "NaN" and v ~= "" then
            if tonumber(v) ~= nil then
                parts[#parts + 1] = string.format('"P%d":%s', i, v)
                valid = valid + 1
            end
        end
    end

    if valid == 0 then
        log.warn("upload_all", "no valid channel")
        send_upload_ack(false, 0)
        return
    end

    local json = "{" .. table.concat(parts, ",") .. "}"
    mqtt_tc:publish(TC_TOPIC_PUB, json, 1)
    log.info("upload_all", string.format("[%d ch] %s", valid, json))
    -- ACK 用第二个字段传 valid 数量, 方便 STM32 侧显示
    send_upload_ack(true, valid)
end

-- =========================================================
-- UART 接收: STM32 -> Air780E
-- 按行解析文本指令
-- =========================================================
sys.taskInit(function()
    local ok = uart.setup(UART_ID, UART_BAUD, 8, 1, 0)
    log.info("uart", "UART2 init:", tostring(ok), "baud=" .. UART_BAUD)
    uart.write(UART_ID, "\r\n\r\n\r\n")

    local rx_buf = ""

    uart.on(UART_ID, "receive", function(id, len)
        while true do
            local s = uart.read(id, 1024)
            if not s or #s == 0 then break end
            rx_buf = rx_buf .. s
        end

        while true do
            local nl_pos = rx_buf:find("\n", 1, true)
            if not nl_pos then break end

            local line = rx_buf:sub(1, nl_pos - 1)
            rx_buf = rx_buf:sub(nl_pos + 1)

            line = line:gsub("\r$", ""):gsub("^%s*(.-)%s*$", "%1")

            if #line > 0 then
                log.info("rx", "STM32: [" .. line .. "]")

                -- upload_all: 批量 12 通道上报 (必须在 upload: 前判断)
                if line:sub(1, 11) == "upload_all:" then
                    handle_upload_all_cmd(line:sub(12))

                -- upload: 单通道上报
                elseif line:sub(1, 7) == "upload:" then
                    handle_upload_cmd(line:sub(8))

                -- PING 心跳
                elseif line:sub(1, 4) == "PING" then
                    uart.write(UART_ID, "ECHO:" .. line .. "\r\n")

                -- 其它 -> EMQX 业务
                else
                    sys.publish("emqx_pub_cmd", line)
                end
            end
        end
    end)

    while true do sys.wait(60000) end
end)

-- =========================================================
-- 网络等待
-- =========================================================
sys.taskInit(function()
    log.info("net", "等待 4G 网络...")
    sys.waitUntil("IP_READY")
    log.info("net", "网络就绪")
    sys.publish("net_ready")
end)

-- =========================================================
-- MQTT [1] EMQX - 业务链路
-- =========================================================
sys.taskInit(function()
    sys.waitUntil("net_ready")

    mqtt_emqx = mqtt.create(nil, EMQX_HOST, EMQX_PORT, false)
    mqtt_emqx:auth("stm32_" .. DEVICE_ID, EMQX_USER, EMQX_PASS)
    mqtt_emqx:autoreconn(true, 3000)

    mqtt_emqx:on(function(mc, event, data, payload)
        if event == "conack" then
            log.info("emqx", "connected")
            mc:subscribe(EMQX_TOPIC_SUB_DATA,   1)
            mc:subscribe(EMQX_TOPIC_SUB_RESULT, 1)
            mc:subscribe(EMQX_TOPIC_SUB_STATUS, 1)
            send_status_frame("READY")
            sys.publish("emqx_ready")

        elseif event == "disconnect" then
            log.warn("emqx", "disconnected")
            send_status_frame("LOST")

        elseif event == "recv" then
            if data == EMQX_TOPIC_SUB_DATA then
                send_data_frame(payload)
                log.info("emqx", "DATA " .. #payload .. " -> STM32")
            elseif data == EMQX_TOPIC_SUB_RESULT then
                local txt = tostring(payload):gsub("^%s*(.-)%s*$", "%1")
                send_result_frame(txt)
                log.info("emqx", "RESULT " .. txt)
            elseif data == EMQX_TOPIC_SUB_STATUS then
                log.info("emqx", "edge status: " .. tostring(payload))
            end
        end
    end)

    mqtt_emqx:connect()

    while true do
        local ret, cmd = sys.waitUntil("emqx_pub_cmd", 300000)
        if ret and cmd then
            if mqtt_emqx and mqtt_emqx:ready() then
                mqtt_emqx:publish(EMQX_TOPIC_PUB_CMD, cmd, 1)
                log.info("emqx", "pub [" .. cmd .. "]")
            else
                log.warn("emqx", "not ready, drop: " .. cmd)
                send_status_frame("LOST")
            end
        end
    end
end)

-- =========================================================
-- MQTT [2] ThingsCloud - 属性上报链路
-- =========================================================
sys.taskInit(function()
    sys.waitUntil("net_ready")

    mqtt_tc = mqtt.create(nil, TC_HOST, TC_PORT, false)
    mqtt_tc:auth(TC_CLIENT_ID, TC_USER, TC_PASS)
    mqtt_tc:autoreconn(true, 5000)

    mqtt_tc:on(function(mc, event, data, payload)
        if event == "conack" then
            log.info("tc", "ThingsCloud connected")
        elseif event == "disconnect" then
            log.warn("tc", "ThingsCloud disconnected")
        elseif event == "sent" then
            log.info("tc", "publish acked")
        end
    end)

    mqtt_tc:connect()

    -- 待机, 只做 keepalive
    while true do sys.wait(60000) end
end)

-- =========================================================
-- 周期性 status 心跳 (30s)
-- =========================================================
sys.taskInit(function()
    sys.waitUntil("emqx_ready")
    while true do
        sys.wait(30000)
        if mqtt_emqx and mqtt_emqx:ready() then
            send_status_frame("READY")
        else
            send_status_frame("LOST")
        end
    end
end)

sys.run()