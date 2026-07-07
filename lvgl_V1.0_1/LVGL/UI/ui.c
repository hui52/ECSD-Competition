/**
 * @file ui_ultrasonic.c
 * @brief ????????????? LVGL ???????
 *        ????? Python Tkinter ?��
 *        ???: 1024x600 RGB565, LVGL 8.3, STM32H743
 *
 *        ???��??????????????? (800 ?????)??
 *        ???��???????????? UI ��????
 */

#include "ui.h"
#include "ui_history.h"
#include "data_save.h"
#include "ds3231.h"
#include "air780epm.h"
#include "w25qxx.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <stdlib.h>



/*====================
 *  STATIC VARIABLES
 *====================*/
ui_app_data_t g_app;
ui_handles_t  g_ui;

/* DDS 当前生效参数 (掉电不保存) */
float   g_dds_freq_mhz = UI_DDS_FREQ_DEFAULT;
uint8_t g_dds_cycle    = UI_DDS_CYCLE_DEFAULT;

/* ?????? (?? Python ?? CH_COLORS ???) */
static const uint32_t ch_colors[UI_CHANNEL_COUNT] = {
    0x00d4aa, 0x3fb950, 0xe3b341, 0xbc8cff,
    0xf85149, 0x58a6ff, 0x00b8d9, 0x57d9a3,
    0xffc400, 0x998dd9, 0xff7452, 0x4cc9f0
};

/*====================
 *  STYLE OBJECTS
 *====================*/
static lv_style_t style_scr;
static lv_style_t style_panel_dark;
static lv_style_t style_panel_sidebar;
static lv_style_t style_card;
static lv_style_t style_card_selected;
static lv_style_t style_btn_accent;
static lv_style_t style_btn_red;
static lv_style_t style_btn_orange;
static lv_style_t style_btn_blue;
static lv_style_t style_btn_green;

/*====================
 *  FORWARD DECLS
 *====================*/
static void _init_styles(void);
static void _build_left_panel(lv_obj_t *parent);
static void _build_chart_area(lv_obj_t *parent);
static void _build_right_panel(lv_obj_t *parent);
static void _build_channel_cards(lv_obj_t *parent);
static void _build_quick_buttons(lv_obj_t *parent);
static void _build_dds_panel(lv_obj_t *parent);
static void _build_log_area(lv_obj_t *parent);

static void _cb_btn_connect(lv_event_t *e);
static void _cb_btn_disconnect(lv_event_t *e);
static void _cb_btn_scan_start(lv_event_t *e);
static void _cb_btn_scan_stop(lv_event_t *e);
static void _cb_btn_quick(lv_event_t *e);
static void _cb_btn_save(lv_event_t *e);
static void _cb_btn_upload(lv_event_t *e);
static void _cb_btn_history(lv_event_t *e);
static void _cb_btn_settime(lv_event_t *e);
static void _cb_btn_mqtt_cfg(lv_event_t *e);
static void _refresh_mqtt_sidebar(void);
static float _demo_random_thickness(uint8_t ch);
static void _cb_channel_click(lv_event_t *e);
static void _cb_ta_speed(lv_event_t *e);
static void _cb_btn_apply_dds(lv_event_t *e);
static void _cb_ta_freq_changed(lv_event_t *e);
static void _update_freq_word_label(void);
static uint32_t _dds_calc_freq_word(float mhz);
static void _cb_screen_click(lv_event_t *e);
static bool _is_descendant(lv_obj_t *obj, lv_obj_t *parent);
static void _scan_timer_cb(lv_timer_t *timer);

/*====================
 *  MQTT CONFIG (掉电保存在 W25Q 头 1 个 subsector)
 *====================*/
#define MQTT_CFG_FLASH_ADDR   0x00000000UL     /* 数据区之前的空白段, 4KB */
#define MQTT_CFG_MAGIC        0x4643514DUL     /* "MQCF" */

typedef struct {
    uint32_t magic;
    char emqx_host[48];
    char emqx_port[8];
    char emqx_id[24];
    char tc_host[48];
    char tc_port[8];
    char tc_client[32];
    uint8_t reserved[84];       /* 补齐到 256 字节 */
} mqtt_cfg_t;

static mqtt_cfg_t s_mqtt_cfg;

static void _mqtt_cfg_defaults(void)
{
    memset(&s_mqtt_cfg, 0, sizeof(s_mqtt_cfg));
    s_mqtt_cfg.magic = MQTT_CFG_MAGIC;
    strncpy(s_mqtt_cfg.emqx_host, "broker.emqx.io",         sizeof(s_mqtt_cfg.emqx_host) - 1);
    strncpy(s_mqtt_cfg.emqx_port, "1883",                   sizeof(s_mqtt_cfg.emqx_port) - 1);
    strncpy(s_mqtt_cfg.emqx_id,   "fpga_001",               sizeof(s_mqtt_cfg.emqx_id)   - 1);
    strncpy(s_mqtt_cfg.tc_host,   "sh-5-mqtt.iot-api.com",  sizeof(s_mqtt_cfg.tc_host)   - 1);
    strncpy(s_mqtt_cfg.tc_port,   "1883",                   sizeof(s_mqtt_cfg.tc_port)   - 1);
    strncpy(s_mqtt_cfg.tc_client, "stm32_ut_monitor",       sizeof(s_mqtt_cfg.tc_client) - 1);
}

static void _mqtt_cfg_load(void)
{
    mqtt_cfg_t buf;
    if (w25qxx_read(MQTT_CFG_FLASH_ADDR, (uint8_t *)&buf, sizeof(buf)) == W25Q_OK &&
        buf.magic == MQTT_CFG_MAGIC) {
        s_mqtt_cfg = buf;
        /* 强制字符串以 0 结尾, 防止旧固件写入的脏数据溢出 */
        s_mqtt_cfg.emqx_host[sizeof(s_mqtt_cfg.emqx_host) - 1] = 0;
        s_mqtt_cfg.emqx_port[sizeof(s_mqtt_cfg.emqx_port) - 1] = 0;
        s_mqtt_cfg.emqx_id  [sizeof(s_mqtt_cfg.emqx_id)   - 1] = 0;
        s_mqtt_cfg.tc_host  [sizeof(s_mqtt_cfg.tc_host)   - 1] = 0;
        s_mqtt_cfg.tc_port  [sizeof(s_mqtt_cfg.tc_port)   - 1] = 0;
        s_mqtt_cfg.tc_client[sizeof(s_mqtt_cfg.tc_client) - 1] = 0;
    } else {
        _mqtt_cfg_defaults();
    }
}

static uint8_t _mqtt_cfg_save_flash(void)
{
    if (w25qxx_erase_subsector(MQTT_CFG_FLASH_ADDR) != W25Q_OK) return 1;
    if (w25qxx_write(MQTT_CFG_FLASH_ADDR,
                     (const uint8_t *)&s_mqtt_cfg, sizeof(s_mqtt_cfg)) != W25Q_OK) return 1;
    return 0;
}

/* 把当前配置通过 UART 推给 Air780E, Lua 侧存 fskv 并重启生效 */
static void _mqtt_cfg_push_to_air780(void)
{
    char buf[96];
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:emqx_host:%s", s_mqtt_cfg.emqx_host); air780e_send_cmd(buf);
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:emqx_port:%s", s_mqtt_cfg.emqx_port); air780e_send_cmd(buf);
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:emqx_id:%s",   s_mqtt_cfg.emqx_id);   air780e_send_cmd(buf);
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:tc_host:%s",   s_mqtt_cfg.tc_host);   air780e_send_cmd(buf);
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:tc_port:%s",   s_mqtt_cfg.tc_port);   air780e_send_cmd(buf);
    lv_snprintf(buf, sizeof(buf), "mqtt_cfg:tc_client:%s", s_mqtt_cfg.tc_client); air780e_send_cmd(buf);
    air780e_send_cmd("mqtt_cfg:apply");
}

static void _refresh_mqtt_sidebar(void)
{
    if (g_ui.lbl_mqtt_emqx) {
        lv_label_set_text_fmt(g_ui.lbl_mqtt_emqx,
                              "[EMQX] ID:\n%s",
                              s_mqtt_cfg.emqx_id);
    }
    if (g_ui.lbl_mqtt_tc) {
        lv_label_set_text_fmt(g_ui.lbl_mqtt_tc,
                              "[Cloud] Client:\n%s",
                              s_mqtt_cfg.tc_client);
    }
}

/*----------------------
 *   MQTT config modal
 *----------------------*/
static lv_obj_t *s_mqcfg_mask     = NULL;
static lv_obj_t *s_ta_emqx_host   = NULL;
static lv_obj_t *s_ta_emqx_port   = NULL;
static lv_obj_t *s_ta_emqx_id     = NULL;
static lv_obj_t *s_ta_tc_host     = NULL;
static lv_obj_t *s_ta_tc_port     = NULL;
static lv_obj_t *s_ta_tc_client   = NULL;

static void _mqcfg_close(void)
{
    if (s_mqcfg_mask) {
        lv_obj_del(s_mqcfg_mask);
        s_mqcfg_mask = NULL;
        s_ta_emqx_host = s_ta_emqx_port = s_ta_emqx_id = NULL;
        s_ta_tc_host   = s_ta_tc_port   = s_ta_tc_client = NULL;
        /* 关闭前把键盘也回默认数字模式 */
        if (g_ui.kb) {
            lv_keyboard_set_mode(g_ui.kb, LV_KEYBOARD_MODE_NUMBER);
            lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

/* 弹框内 TA 的聚焦回调
 *   user_data = 键盘模式 (LV_KEYBOARD_MODE_TEXT_LOWER 或 _NUMBER)
 */
static void _cb_ta_mqcfg(lv_event_t *e)
{
    lv_event_code_t code = lv_event_get_code(e);
    lv_obj_t *ta = lv_event_get_target(e);
    if (!g_ui.kb) return;

    if (code == LV_EVENT_FOCUSED) {
        lv_keyboard_mode_t mode =
            (lv_keyboard_mode_t)(uintptr_t)lv_event_get_user_data(e);
        lv_keyboard_set_mode(g_ui.kb, mode);
        lv_keyboard_set_textarea(g_ui.kb, ta);
        lv_obj_clear_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
        lv_obj_move_foreground(g_ui.kb);
    } else if (code == LV_EVENT_DEFOCUSED ||
               code == LV_EVENT_READY    || code == LV_EVENT_CANCEL) {
        lv_keyboard_set_textarea(g_ui.kb, NULL);
        lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
        lv_keyboard_set_mode(g_ui.kb, LV_KEYBOARD_MODE_NUMBER);
    }
}

/* 创建一行: label + textarea */
static lv_obj_t *_mqcfg_add_row(lv_obj_t *parent, const char *title,
                                const char *init_text, int max_chars,
                                lv_keyboard_mode_t kb_mode)
{
    lv_obj_t *row = lv_obj_create(parent);
    lv_obj_remove_style_all(row);
    lv_obj_set_size(row, LV_PCT(100), 40);
    lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(row, LV_FLEX_ALIGN_START,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_pad_column(row, 8, 0);

    lv_obj_t *lbl = lv_label_create(row);
    lv_label_set_text(lbl, title);
    lv_obj_set_width(lbl, 110);
    lv_obj_set_style_text_color(lbl, UI_COLOR_TEXT_SECOND, 0);
    lv_obj_set_style_text_font(lbl, &font_24, 0);

    lv_obj_t *ta = lv_textarea_create(row);
    lv_textarea_set_one_line(ta, true);
    lv_textarea_set_max_length(ta, max_chars);
    lv_textarea_set_text(ta, init_text);
    lv_obj_set_flex_grow(ta, 1);
    lv_obj_set_height(ta, 34);
    lv_obj_set_style_bg_color(ta, UI_COLOR_BG_INPUT, 0);
    lv_obj_set_style_text_color(ta, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_border_color(ta, UI_COLOR_BORDER, 0);
    lv_obj_add_event_cb(ta, _cb_ta_mqcfg, LV_EVENT_FOCUSED,
                        (void *)(uintptr_t)kb_mode);
    lv_obj_add_event_cb(ta, _cb_ta_mqcfg, LV_EVENT_DEFOCUSED,
                        (void *)(uintptr_t)kb_mode);
    lv_obj_add_event_cb(ta, _cb_ta_mqcfg, LV_EVENT_READY,
                        (void *)(uintptr_t)kb_mode);
    lv_obj_add_event_cb(ta, _cb_ta_mqcfg, LV_EVENT_CANCEL,
                        (void *)(uintptr_t)kb_mode);
    return ta;
}

static void _cb_mqcfg_save(lv_event_t *e)
{
    (void)e;
    if (!s_ta_emqx_host) return;

    /* 从 TA 拷回 s_mqtt_cfg (逐字段, 保证不溢出) */
    #define _COPY_FIELD(dst, ta) do {                                     \
        const char *_s = lv_textarea_get_text(ta);                        \
        size_t _cap = sizeof(dst);                                        \
        strncpy((dst), _s ? _s : "", _cap - 1);                           \
        (dst)[_cap - 1] = 0;                                              \
    } while (0)

    _COPY_FIELD(s_mqtt_cfg.emqx_host, s_ta_emqx_host);
    _COPY_FIELD(s_mqtt_cfg.emqx_port, s_ta_emqx_port);
    _COPY_FIELD(s_mqtt_cfg.emqx_id,   s_ta_emqx_id);
    _COPY_FIELD(s_mqtt_cfg.tc_host,   s_ta_tc_host);
    _COPY_FIELD(s_mqtt_cfg.tc_port,   s_ta_tc_port);
    _COPY_FIELD(s_mqtt_cfg.tc_client, s_ta_tc_client);
    #undef _COPY_FIELD

    s_mqtt_cfg.magic = MQTT_CFG_MAGIC;

    /* 1. 存 Flash */
    if (_mqtt_cfg_save_flash() != 0) {
        ui_log_append("MQTT cfg: FLASH save FAILED");
        _mqcfg_close();
        return;
    }
    ui_log_append("MQTT cfg saved to flash");

    /* 2. 侧栏文字立即刷新 */
    _refresh_mqtt_sidebar();

    /* 3. 推给 Air780E (Lua 端存 fskv 并重启) */
    if (air780e_get_state() == AIR_STATE_READY) {
        _mqtt_cfg_push_to_air780();
        ui_log_append("MQTT cfg -> Air780E (rebooting)");
    } else {
        ui_log_append("Air780E offline, cfg saved locally only");
    }

    _mqcfg_close();
}

static void _cb_mqcfg_cancel(lv_event_t *e) { (void)e; _mqcfg_close(); }

static void _show_mqtt_cfg_dialog(void)
{
    if (s_mqcfg_mask) return;

    /* 半透明遮罩 */
    s_mqcfg_mask = lv_obj_create(lv_scr_act());
    lv_obj_remove_style_all(s_mqcfg_mask);
    lv_obj_set_size(s_mqcfg_mask, LV_PCT(100), LV_PCT(100));
    lv_obj_set_style_bg_color(s_mqcfg_mask, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_mqcfg_mask, LV_OPA_60, 0);
    lv_obj_clear_flag(s_mqcfg_mask, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_move_foreground(s_mqcfg_mask);

    /* 对话框主体, 放在屏幕上半区, 给底部键盘留位置 */
    lv_obj_t *dlg = lv_obj_create(s_mqcfg_mask);
    lv_obj_set_size(dlg, 720, 290);
    lv_obj_align(dlg, LV_ALIGN_TOP_MID, 0, 8);
    lv_obj_set_style_bg_color(dlg, UI_COLOR_BG_PANEL, 0);
    lv_obj_set_style_bg_opa(dlg, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(dlg, UI_COLOR_BORDER, 0);
    lv_obj_set_style_border_width(dlg, 1, 0);
    lv_obj_set_style_radius(dlg, 8, 0);
    lv_obj_set_style_pad_all(dlg, 14, 0);
    lv_obj_set_flex_flow(dlg, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(dlg, LV_FLEX_ALIGN_START,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(dlg, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_pad_row(dlg, 4, 0);

    /* 顶栏: 标题 + 保存 + 取消 */
    lv_obj_t *hdr = lv_obj_create(dlg);
    lv_obj_remove_style_all(hdr);
    lv_obj_set_size(hdr, LV_PCT(100), 42);
    lv_obj_set_flex_flow(hdr, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(hdr, LV_FLEX_ALIGN_SPACE_BETWEEN,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(hdr, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *title = lv_label_create(hdr);
    lv_label_set_text(title, "MQTT 设置");
    lv_obj_set_style_text_font(title, &font_24, 0);
    lv_obj_set_style_text_color(title, UI_COLOR_TEXT_PRIMARY, 0);

    lv_obj_t *btns_wrap = lv_obj_create(hdr);
    lv_obj_remove_style_all(btns_wrap);
    lv_obj_set_size(btns_wrap, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
    lv_obj_set_flex_flow(btns_wrap, LV_FLEX_FLOW_ROW);
    lv_obj_set_style_pad_column(btns_wrap, 8, 0);
    lv_obj_clear_flag(btns_wrap, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *btn_ok = lv_btn_create(btns_wrap);
    lv_obj_add_style(btn_ok, &style_btn_green, 0);
    lv_obj_set_size(btn_ok, 100, 36);
    lv_obj_add_event_cb(btn_ok, _cb_mqcfg_save, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_ok = lv_label_create(btn_ok);
    lv_label_set_text(lbl_ok, "保存");
    lv_obj_set_style_text_font(lbl_ok, &font_24, 0);
    lv_obj_center(lbl_ok);

    lv_obj_t *btn_cancel = lv_btn_create(btns_wrap);
    lv_obj_add_style(btn_cancel, &style_btn_red, 0);
    lv_obj_set_size(btn_cancel, 100, 36);
    lv_obj_add_event_cb(btn_cancel, _cb_mqcfg_cancel, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_c = lv_label_create(btn_cancel);
    lv_label_set_text(lbl_c, "取消");
    lv_obj_set_style_text_font(lbl_c, &font_24, 0);
    lv_obj_center(lbl_c);

    /* 6 行编辑框 */
    s_ta_emqx_host = _mqcfg_add_row(dlg, "EMQX Host",   s_mqtt_cfg.emqx_host,
                                    sizeof(s_mqtt_cfg.emqx_host) - 1, LV_KEYBOARD_MODE_TEXT_LOWER);
    s_ta_emqx_port = _mqcfg_add_row(dlg, "EMQX Port",   s_mqtt_cfg.emqx_port,
                                    sizeof(s_mqtt_cfg.emqx_port) - 1, LV_KEYBOARD_MODE_NUMBER);
    s_ta_emqx_id   = _mqcfg_add_row(dlg, "Device ID",   s_mqtt_cfg.emqx_id,
                                    sizeof(s_mqtt_cfg.emqx_id)   - 1, LV_KEYBOARD_MODE_TEXT_LOWER);
    s_ta_tc_host   = _mqcfg_add_row(dlg, "TC Host",     s_mqtt_cfg.tc_host,
                                    sizeof(s_mqtt_cfg.tc_host)   - 1, LV_KEYBOARD_MODE_TEXT_LOWER);
    s_ta_tc_port   = _mqcfg_add_row(dlg, "TC Port",     s_mqtt_cfg.tc_port,
                                    sizeof(s_mqtt_cfg.tc_port)   - 1, LV_KEYBOARD_MODE_NUMBER);
    s_ta_tc_client = _mqcfg_add_row(dlg, "TC Client",   s_mqtt_cfg.tc_client,
                                    sizeof(s_mqtt_cfg.tc_client) - 1, LV_KEYBOARD_MODE_TEXT_LOWER);
}

static void _cb_btn_mqtt_cfg(lv_event_t *e) { (void)e; _show_mqtt_cfg_dialog(); }

/*====================
 *  INIT STYLES
 *====================*/
static void _init_styles(void)
{
    /* ??????? */
    lv_style_init(&style_scr);
    lv_style_set_bg_color(&style_scr, UI_COLOR_BG_MAIN);
    lv_style_set_bg_opa(&style_scr, LV_OPA_COVER);

    /* ?????? */
    lv_style_init(&style_panel_dark);
    lv_style_set_bg_color(&style_panel_dark, UI_COLOR_BG_PANEL);
    lv_style_set_bg_opa(&style_panel_dark, LV_OPA_COVER);
    lv_style_set_border_color(&style_panel_dark, UI_COLOR_BORDER);
    lv_style_set_border_width(&style_panel_dark, 1);
    lv_style_set_radius(&style_panel_dark, 6);
    lv_style_set_pad_all(&style_panel_dark, 8);

    /* ????? */
    lv_style_init(&style_panel_sidebar);
    lv_style_set_bg_color(&style_panel_sidebar, UI_COLOR_BG_SIDEBAR);
    lv_style_set_bg_opa(&style_panel_sidebar, LV_OPA_COVER);
    lv_style_set_border_color(&style_panel_sidebar, UI_COLOR_BORDER);
    lv_style_set_border_width(&style_panel_sidebar, 1);
    lv_style_set_border_side(&style_panel_sidebar, LV_BORDER_SIDE_RIGHT);
    lv_style_set_radius(&style_panel_sidebar, 0);
    lv_style_set_pad_all(&style_panel_sidebar, 10);

    /* ?????? */
    lv_style_init(&style_card);
    lv_style_set_bg_color(&style_card, UI_COLOR_BG_PANEL);
    lv_style_set_bg_opa(&style_card, LV_OPA_COVER);
    lv_style_set_border_width(&style_card, 1);
    lv_style_set_border_color(&style_card, UI_COLOR_BORDER);
    lv_style_set_radius(&style_card, 6);
    lv_style_set_pad_all(&style_card, 4);

    /* ??��?? */
    lv_style_init(&style_card_selected);
    lv_style_set_border_width(&style_card_selected, 3);

    /* ??????: ???? */
    lv_style_init(&style_btn_accent);
    lv_style_set_bg_color(&style_btn_accent, UI_COLOR_ACCENT);
    lv_style_set_bg_opa(&style_btn_accent, LV_OPA_COVER);
    lv_style_set_text_color(&style_btn_accent, UI_COLOR_BG_MAIN);
    lv_style_set_radius(&style_btn_accent, 6);
    lv_style_set_pad_ver(&style_btn_accent, 8);
    lv_style_set_pad_hor(&style_btn_accent, 12);
    lv_style_set_border_width(&style_btn_accent, 0);

    /* ??????: ?? */
    lv_style_init(&style_btn_red);
    lv_style_set_bg_color(&style_btn_red, UI_COLOR_RED);
    lv_style_set_bg_opa(&style_btn_red, LV_OPA_COVER);
    lv_style_set_text_color(&style_btn_red, lv_color_white());
    lv_style_set_radius(&style_btn_red, 6);
    lv_style_set_pad_ver(&style_btn_red, 8);
    lv_style_set_pad_hor(&style_btn_red, 12);
    lv_style_set_border_width(&style_btn_red, 0);

    /* ??????: ?? */
    lv_style_init(&style_btn_orange);
    lv_style_set_bg_color(&style_btn_orange, UI_COLOR_ORANGE);
    lv_style_set_bg_opa(&style_btn_orange, LV_OPA_COVER);
    lv_style_set_text_color(&style_btn_orange, lv_color_white());
    lv_style_set_radius(&style_btn_orange, 6);
    lv_style_set_pad_ver(&style_btn_orange, 6);
    lv_style_set_pad_hor(&style_btn_orange, 10);
    lv_style_set_border_width(&style_btn_orange, 0);

    /* ??????: ?? */
    lv_style_init(&style_btn_blue);
    lv_style_set_bg_color(&style_btn_blue, UI_COLOR_BLUE);
    lv_style_set_bg_opa(&style_btn_blue, LV_OPA_COVER);
    lv_style_set_text_color(&style_btn_blue, lv_color_white());
    lv_style_set_radius(&style_btn_blue, 6);
    lv_style_set_pad_ver(&style_btn_blue, 8);
    lv_style_set_pad_hor(&style_btn_blue, 12);
    lv_style_set_border_width(&style_btn_blue, 0);

    /* ??????: ?? */
    lv_style_init(&style_btn_green);
    lv_style_set_bg_color(&style_btn_green, UI_COLOR_GREEN);
    lv_style_set_bg_opa(&style_btn_green, LV_OPA_COVER);
    lv_style_set_text_color(&style_btn_green, UI_COLOR_BG_MAIN);
    lv_style_set_radius(&style_btn_green, 6);
    lv_style_set_pad_ver(&style_btn_green, 10);
    lv_style_set_pad_hor(&style_btn_green, 15);
    lv_style_set_border_width(&style_btn_green, 0);
}

/*====================
 *  UI INIT
 *====================*/
void ui_init(void)
{
    /* ???????????? */
    memset(&g_app, 0, sizeof(g_app));
    memset(&g_ui, 0, sizeof(g_ui));
    g_app.sound_speed = UI_SOUND_SPEED_DEFAULT;
    g_app.scan_state  = SCAN_IDLE;
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        strcpy(g_app.thickness_str[i], "00.00");
    }

    _init_styles();

    /* 用系统 tick 播种 rand(), 让 demo 随机值每次开机都不同 */
    srand((unsigned int)HAL_GetTick());

    /* 从 W25Q Flash 读回 MQTT 配置 (侧栏和弹框都要用) */
    _mqtt_cfg_load();

    /* ?????????????????? */
    g_ui.scr = lv_scr_act();
    lv_obj_add_style(g_ui.scr, &style_scr, 0);
    lv_obj_add_event_cb(g_ui.scr, _cb_screen_click, LV_EVENT_CLICKED, NULL);

    /* ============ ??????: ??(180px) | ??(????) | ??(???+????) ============ */

    /* --- ?????? --- */
    g_ui.panel_left = lv_obj_create(g_ui.scr);
    lv_obj_add_style(g_ui.panel_left, &style_panel_sidebar, 0);
    lv_obj_set_size(g_ui.panel_left, 180, 600);
    lv_obj_set_pos(g_ui.panel_left, 0, 0);
    lv_obj_clear_flag(g_ui.panel_left, LV_OBJ_FLAG_SCROLLABLE);
    _build_left_panel(g_ui.panel_left);

    /* --- ?��??????? --- */
    lv_obj_t *chart_container = lv_obj_create(g_ui.scr);
    lv_obj_add_style(chart_container, &style_panel_dark, 0);
    lv_obj_set_pos(chart_container, 184, 4);
    lv_obj_set_size(chart_container, 540, 370);
    lv_obj_clear_flag(chart_container, LV_OBJ_FLAG_SCROLLABLE);
    _build_chart_area(chart_container);

    /* --- ?????????? --- */
    lv_obj_t *right_container = lv_obj_create(g_ui.scr);
    lv_obj_set_style_bg_color(right_container, UI_COLOR_BG_MAIN, 0);
    lv_obj_set_style_bg_opa(right_container, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(right_container, 0, 0);
    lv_obj_set_style_pad_all(right_container, 4, 0);
    lv_obj_set_pos(right_container, 728, 0);
    lv_obj_set_size(right_container, 296, 600);
    lv_obj_set_flex_flow(right_container, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_style_pad_row(right_container, 4, 0);
    _build_right_panel(right_container);

    /* --- ???: DDS 参数 + ????? + ??? --- */
    lv_obj_t *bottom_container = lv_obj_create(g_ui.scr);
    lv_obj_set_style_bg_color(bottom_container, UI_COLOR_BG_MAIN, 0);
    lv_obj_set_style_bg_opa(bottom_container, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(bottom_container, 0, 0);
    lv_obj_set_style_pad_all(bottom_container, 4, 0);
    lv_obj_set_pos(bottom_container, 184, 378);
    lv_obj_set_size(bottom_container, 540, 222);
    lv_obj_set_flex_flow(bottom_container, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_style_pad_row(bottom_container, 4, 0);

    _build_dds_panel(bottom_container);
    _build_quick_buttons(bottom_container);
    _build_log_area(bottom_container);

    /* 选中通道 0 */
    ui_select_channel(0);

    /* ──────────────────────────────────────────────────────────
     * 初始状态: 等待 4G/MQTT 链路就绪
     * 不再加载 DEMO 数据, 不再生成模拟波形, 厚度默认 "--.--"
     * ────────────────────────────────────────────────────────── */
    ui_set_connection_status(0);   /* 先标 Offline */
    ui_clear_wave();

    /* 12 通道厚度初始化为 "--.--" */
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        ui_update_thickness(i, -1.0f);   /* 负值约定为"未测量" */
    }

    ui_log_append("System starting...");
    ui_log_append("Waiting for 4G/MQTT...");

    /* ── 创建历史记录页面 (隐藏, 不显示) ── */
    ui_history_create();
}

static bool _is_descendant(lv_obj_t *obj, lv_obj_t *parent)
{
    while (obj != NULL) {
        if (obj == parent) return true;
        obj = lv_obj_get_parent(obj);
    }
    return false;
}

static void _cb_ta_speed(lv_event_t *e)
{
    lv_event_code_t code = lv_event_get_code(e);
    lv_obj_t *ta = lv_event_get_target(e);

    if (g_ui.kb == NULL) return;

    if (code == LV_EVENT_FOCUSED) {
        lv_keyboard_set_textarea(g_ui.kb, ta);
        lv_obj_clear_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
        lv_obj_move_foreground(g_ui.kb);
        lv_obj_scroll_to_view_recursive(ta, LV_ANIM_OFF);
    } else if (code == LV_EVENT_DEFOCUSED || code == LV_EVENT_READY || code == LV_EVENT_CANCEL) {
        lv_keyboard_set_textarea(g_ui.kb, NULL);
        lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
    }
}

static void _cb_screen_click(lv_event_t *e)
{
    lv_obj_t *target = lv_event_get_target(e);

    if (g_ui.kb == NULL) return;

    /* MQTT 设置弹框打开时, 完全不由 _cb_screen_click 收起键盘,
       弹框内切换 TA 的失焦/聚焦会自己处理 */
    if (s_mqcfg_mask) return;

    /* 点击仍在输入框、键盘本身或键盘子元素上 → 不收起 */
    if (target == g_ui.ta_speed || target == g_ui.ta_freq || target == g_ui.ta_cycle ||
        target == g_ui.kb || _is_descendant(target, g_ui.kb)) {
        return;
    }

    /* 任意聚焦中的数字输入框都收起 */
    uint8_t any_focused = 0;
    lv_obj_t *tas[] = { g_ui.ta_speed, g_ui.ta_freq, g_ui.ta_cycle };
    for (int i = 0; i < 3; i++) {
        if (tas[i] && lv_obj_has_state(tas[i], LV_STATE_FOCUSED)) {
            lv_obj_clear_state(tas[i], LV_STATE_FOCUSED);
            any_focused = 1;
        }
    }
    if (any_focused) {
        lv_keyboard_set_textarea(g_ui.kb, NULL);
        lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
    }
}

/*====================
 *  LEFT PANEL
 *====================*/
static void _build_left_panel(lv_obj_t *parent)
{
    /* ???? */
    g_ui.lbl_title = lv_label_create(parent);
    lv_label_set_text(g_ui.lbl_title, "UT Monitor");
    lv_obj_set_style_text_color(g_ui.lbl_title, UI_COLOR_ACCENT, 0);
     lv_obj_set_style_text_font(g_ui.lbl_title, &lv_font_montserrat_14, 0);
    lv_obj_align(g_ui.lbl_title, LV_ALIGN_TOP_MID, 0, 5);

    /* ?????? */
    g_ui.lbl_status = lv_label_create(parent);
    lv_label_set_text(g_ui.lbl_status, LV_SYMBOL_CLOSE " Offline");
    lv_obj_set_style_text_color(g_ui.lbl_status, UI_COLOR_RED, 0);
    lv_obj_align(g_ui.lbl_status, LV_ALIGN_TOP_MID, 0, 28);

    /* ?????? */
    g_ui.btn_connect = lv_btn_create(parent);
    lv_obj_add_style(g_ui.btn_connect, &style_btn_green, 0);
    lv_obj_set_size(g_ui.btn_connect, 155, 40);
    lv_obj_align(g_ui.btn_connect, LV_ALIGN_TOP_MID, 0, 55);
    lv_obj_add_event_cb(g_ui.btn_connect, _cb_btn_connect, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl = lv_label_create(g_ui.btn_connect);
    lv_label_set_text(lbl, LV_SYMBOL_WIFI " Connect");
    lv_obj_center(lbl);

    /* ?????? (???????) */
    g_ui.btn_disconnect = lv_btn_create(parent);
    lv_obj_add_style(g_ui.btn_disconnect, &style_btn_red, 0);
    lv_obj_set_size(g_ui.btn_disconnect, 155, 40);
    lv_obj_align(g_ui.btn_disconnect, LV_ALIGN_TOP_MID, 0, 55);
    lv_obj_add_event_cb(g_ui.btn_disconnect, _cb_btn_disconnect, LV_EVENT_CLICKED, NULL);
    lbl = lv_label_create(g_ui.btn_disconnect);
    lv_label_set_text(lbl, LV_SYMBOL_POWER " Disconnect");
    lv_obj_center(lbl);
    lv_obj_add_flag(g_ui.btn_disconnect, LV_OBJ_FLAG_HIDDEN);

    /* ── 声速标题 (合并单位到同一行) ── */
    lv_obj_t *lbl_speed_title = lv_label_create(parent);
    lv_label_set_text(lbl_speed_title, "声速 (m/s)");
    lv_obj_set_style_text_color(lbl_speed_title, UI_COLOR_TEXT_SECOND, 0);
    lv_obj_set_style_text_font(lbl_speed_title, &font_24, 0);
    lv_obj_align(lbl_speed_title, LV_ALIGN_TOP_MID, 0, 110);

    g_ui.ta_speed = lv_textarea_create(parent);
    lv_textarea_set_one_line(g_ui.ta_speed, true);
    lv_textarea_set_text(g_ui.ta_speed, "5925");
    lv_obj_set_size(g_ui.ta_speed, 140, 36);
    lv_obj_align(g_ui.ta_speed, LV_ALIGN_TOP_MID, 0, 145);
    lv_obj_set_style_bg_color(g_ui.ta_speed, UI_COLOR_BG_INPUT, 0);
    lv_obj_set_style_text_color(g_ui.ta_speed, UI_COLOR_ACCENT, 0);
    lv_obj_set_style_border_color(g_ui.ta_speed, UI_COLOR_ACCENT, 0);
    lv_obj_add_event_cb(g_ui.ta_speed, _cb_ta_speed, LV_EVENT_FOCUSED, NULL);
    lv_obj_add_event_cb(g_ui.ta_speed, _cb_ta_speed, LV_EVENT_DEFOCUSED, NULL);
    lv_obj_add_event_cb(g_ui.ta_speed, _cb_ta_speed, LV_EVENT_READY, NULL);
    lv_obj_add_event_cb(g_ui.ta_speed, _cb_ta_speed, LV_EVENT_CANCEL, NULL);

    g_ui.kb = lv_keyboard_create(g_ui.scr);
    lv_keyboard_set_mode(g_ui.kb, LV_KEYBOARD_MODE_NUMBER);
    lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
    lv_obj_set_width(g_ui.kb, LV_PCT(100));
    lv_obj_set_style_max_height(g_ui.kb, LV_VER_RES / 2, 0);
    lv_obj_align(g_ui.kb, LV_ALIGN_BOTTOM_MID, 0, 0);

    /* ── MQTT 信息 (精简版, 详细内容点"MQTT 设置"看) ── */
    lv_obj_t *lbl_mqtt_hdr = lv_label_create(parent);
    lv_label_set_text(lbl_mqtt_hdr, "--- MQTT ---");
    lv_obj_set_style_text_color(lbl_mqtt_hdr, UI_COLOR_ACCENT, 0);
    lv_obj_align(lbl_mqtt_hdr, LV_ALIGN_TOP_MID, 0, 210);

    /* EMQX 设备 ID */
    g_ui.lbl_mqtt_emqx = lv_label_create(parent);
    lv_obj_set_style_text_color(g_ui.lbl_mqtt_emqx, UI_COLOR_TEXT_PRIMARY, 0);
    lv_label_set_long_mode(g_ui.lbl_mqtt_emqx, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(g_ui.lbl_mqtt_emqx, 155);
    lv_obj_align(g_ui.lbl_mqtt_emqx, LV_ALIGN_TOP_MID, 0, 240);

    /* ThingsCloud Client ID */
    g_ui.lbl_mqtt_tc = lv_label_create(parent);
    lv_obj_set_style_text_color(g_ui.lbl_mqtt_tc, UI_COLOR_TEXT_PRIMARY, 0);
    lv_label_set_long_mode(g_ui.lbl_mqtt_tc, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(g_ui.lbl_mqtt_tc, 155);
    lv_obj_align(g_ui.lbl_mqtt_tc, LV_ALIGN_TOP_MID, 0, 290);

    /* MQTT 链路当前状态 */
    lv_obj_t *lbl_mqtt_state_title = lv_label_create(parent);
    lv_label_set_text(lbl_mqtt_state_title, "Link:");
    lv_obj_set_style_text_color(lbl_mqtt_state_title, UI_COLOR_TEXT_SECOND, 0);
    lv_obj_align(lbl_mqtt_state_title, LV_ALIGN_TOP_MID, -40, 350);

    g_ui.lbl_mqtt_state = lv_label_create(parent);
    lv_label_set_text(g_ui.lbl_mqtt_state, "OFFLINE");
    lv_obj_set_style_text_color(g_ui.lbl_mqtt_state, UI_COLOR_RED, 0);
    lv_obj_align(g_ui.lbl_mqtt_state, LV_ALIGN_TOP_MID, 25, 350);

    /* ── "MQTT 设置" 按钮 ── */
    lv_obj_t *btn_mqtt_cfg = lv_btn_create(parent);
    lv_obj_add_style(btn_mqtt_cfg, &style_btn_orange, 0);
    lv_obj_set_size(btn_mqtt_cfg, 155, 34);
    lv_obj_align(btn_mqtt_cfg, LV_ALIGN_TOP_MID, 0, 385);
    lv_obj_add_event_cb(btn_mqtt_cfg, _cb_btn_mqtt_cfg, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_bmc = lv_label_create(btn_mqtt_cfg);
    lv_label_set_text(lbl_bmc, "MQTT 设置");
    lv_obj_set_style_text_font(lbl_bmc, &font_24, 0);
    lv_obj_center(lbl_bmc);

    _refresh_mqtt_sidebar();
}

/*====================
 *  CHART AREA
 *====================*/
static void _build_chart_area(lv_obj_t *parent)
{
    /* ???? */
    lv_obj_t *lbl = lv_label_create(parent);
    lv_label_set_text(lbl, "波形 (800pts)");
    lv_obj_set_style_text_color(lbl, UI_COLOR_ACCENT, 0);
    lv_obj_set_style_text_font(lbl, &font_24, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_MID, 0, 0);

    /* ????? */
    g_ui.chart = lv_chart_create(parent);
    lv_obj_set_size(g_ui.chart, 516, 320);
    lv_obj_align(g_ui.chart, LV_ALIGN_BOTTOM_MID, 0, -5);

    lv_chart_set_type(g_ui.chart, LV_CHART_TYPE_LINE);
    lv_chart_set_point_count(g_ui.chart, UI_WAVE_POINTS);
    lv_chart_set_range(g_ui.chart, LV_CHART_AXIS_PRIMARY_Y, 0, 260);
    lv_chart_set_div_line_count(g_ui.chart, 5, 8);
    lv_chart_set_update_mode(g_ui.chart, LV_CHART_UPDATE_MODE_SHIFT);

    /* ?????? */
    lv_obj_set_style_bg_color(g_ui.chart, UI_COLOR_BG_MAIN, 0);
    lv_obj_set_style_bg_opa(g_ui.chart, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(g_ui.chart, UI_COLOR_BORDER, 0);
    lv_obj_set_style_line_color(g_ui.chart, lv_color_hex(0x30363d), LV_PART_MAIN);
    lv_obj_set_style_line_opa(g_ui.chart, LV_OPA_30, LV_PART_MAIN);

    /* ??????? */
    g_ui.chart_series = lv_chart_add_series(g_ui.chart, UI_COLOR_ACCENT,
                                             LV_CHART_AXIS_PRIMARY_Y);

    /* ?????????????????? */
    lv_obj_set_style_size(g_ui.chart, 0, LV_PART_INDICATOR);

    /* ???????? */
    for (int i = 0; i < UI_WAVE_POINTS; i++) {
        lv_chart_set_next_value(g_ui.chart, g_ui.chart_series, 0);
    }
}

/*====================
 *  RIGHT PANEL
 *====================*/
static void _build_right_panel(lv_obj_t *parent)
{
    /* ???? ????????? ???? */
    lv_obj_t *scan_panel = lv_obj_create(parent);
    lv_obj_add_style(scan_panel, &style_panel_dark, 0);
    lv_obj_set_size(scan_panel, LV_PCT(100), 92);
    lv_obj_clear_flag(scan_panel, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_border_color(scan_panel, UI_COLOR_ORANGE, 0);

    lv_obj_t *scan_title = lv_label_create(scan_panel);
    lv_label_set_text(scan_title, "12-CH Auto Scan");
    lv_obj_set_style_text_color(scan_title, UI_COLOR_ORANGE, 0);
    lv_obj_align(scan_title, LV_ALIGN_TOP_LEFT, 0, 0);

    /* ?????? */
    g_ui.btn_scan_start = lv_btn_create(scan_panel);
    lv_obj_add_style(g_ui.btn_scan_start, &style_btn_orange, 0);
    lv_obj_set_size(g_ui.btn_scan_start, 150, 30);
    lv_obj_align(g_ui.btn_scan_start, LV_ALIGN_TOP_LEFT, 0, 18);
    lv_obj_add_event_cb(g_ui.btn_scan_start, _cb_btn_scan_start, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_start = lv_label_create(g_ui.btn_scan_start);
    lv_label_set_text(lbl_start, LV_SYMBOL_PLAY " Start Scan");
    lv_obj_center(lbl_start);

    /* ????? */
    g_ui.btn_scan_stop = lv_btn_create(scan_panel);
    lv_obj_add_style(g_ui.btn_scan_stop, &style_btn_red, 0);
    lv_obj_set_size(g_ui.btn_scan_stop, 100, 30);
    lv_obj_align(g_ui.btn_scan_stop, LV_ALIGN_TOP_RIGHT, 0, 18);
    lv_obj_add_event_cb(g_ui.btn_scan_stop, _cb_btn_scan_stop, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_stop_s = lv_label_create(g_ui.btn_scan_stop);
    lv_label_set_text(lbl_stop_s, LV_SYMBOL_STOP " Stop");
    lv_obj_center(lbl_stop_s);

    /* ?????? */
    g_ui.lbl_scan_progress = lv_label_create(scan_panel);
    lv_label_set_text(g_ui.lbl_scan_progress, "Idle");
    lv_obj_set_style_text_color(g_ui.lbl_scan_progress, UI_COLOR_ORANGE, 0);
    lv_obj_align(g_ui.lbl_scan_progress, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_label_set_long_mode(g_ui.lbl_scan_progress, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_width(g_ui.lbl_scan_progress, 270);

    /* ???? ????? ???? */
    g_ui.lbl_ch_status = lv_label_create(parent);
    lv_label_set_text(g_ui.lbl_ch_status, LV_SYMBOL_OK " CH01 Active");
    lv_obj_set_style_text_color(g_ui.lbl_ch_status, lv_color_hex(ch_colors[0]), 0);

    /* ???? 12��?????? ???? */
    g_ui.channel_panel = lv_obj_create(parent);
    lv_obj_set_style_bg_color(g_ui.channel_panel, UI_COLOR_BG_MAIN, 0);
    lv_obj_set_style_bg_opa(g_ui.channel_panel, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(g_ui.channel_panel, 0, 0);
    lv_obj_set_style_pad_all(g_ui.channel_panel, 2, 0);
    lv_obj_set_size(g_ui.channel_panel, LV_PCT(100), LV_SIZE_CONTENT);
    lv_obj_set_flex_grow(g_ui.channel_panel, 1);
    lv_obj_set_flex_flow(g_ui.channel_panel, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_style_pad_row(g_ui.channel_panel, 4, 0);
    lv_obj_set_style_pad_column(g_ui.channel_panel, 4, 0);

    _build_channel_cards(g_ui.channel_panel);

    /* ── 设置时间 按钮 (蓝色, 历史按钮上方) ── */
    lv_obj_t *btn_settime = lv_btn_create(parent);
    lv_obj_add_style(btn_settime, &style_btn_blue, 0);
    lv_obj_set_size(btn_settime, LV_PCT(100), 36);
    lv_obj_add_event_cb(btn_settime, _cb_btn_settime, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_st = lv_label_create(btn_settime);
    lv_label_set_text(lbl_st, " 设置时间");
    lv_obj_set_style_text_font(lbl_st, &font_24, 0);
    lv_obj_center(lbl_st);

    /* ── History 按钮 (蓝色, CH11/CH12 下方) ── */
    lv_obj_t *btn_history = lv_btn_create(parent);
    lv_obj_add_style(btn_history, &style_btn_blue, 0);
    lv_obj_set_size(btn_history, LV_PCT(100), 36);
    lv_obj_add_event_cb(btn_history, _cb_btn_history, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_hist = lv_label_create(btn_history);
    lv_label_set_text(lbl_hist,  " 历史");
    lv_obj_set_style_text_font(lbl_hist, &font_24, 0);
    lv_obj_center(lbl_hist);
}

/*====================
 *  CHANNEL CARDS
 *====================*/
static void _build_channel_cards(lv_obj_t *parent)
{
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        /* ???????: 2?��???????? 186px ?? */
        lv_obj_t *card = lv_obj_create(parent);
        lv_obj_add_style(card, &style_card, 0);
        lv_obj_set_size(card, 135, 44);
        lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);
        lv_obj_set_style_border_color(card, lv_color_hex(ch_colors[i]), 0);

        /* ????? */
        char ch_name[8];
        lv_snprintf(ch_name, sizeof(ch_name), "CH%02d", i + 1);
        g_ui.channel_labels[i] = lv_label_create(card);
        lv_label_set_text(g_ui.channel_labels[i], ch_name);
        lv_obj_set_style_text_color(g_ui.channel_labels[i], lv_color_hex(ch_colors[i]), 0);
        lv_obj_set_style_text_font(g_ui.channel_labels[i], &lv_font_montserrat_12, 0);
        lv_obj_align(g_ui.channel_labels[i], LV_ALIGN_LEFT_MID, 0, 0);

        /* ???? */
        g_ui.channel_values[i] = lv_label_create(card);
        lv_label_set_text(g_ui.channel_values[i], "00.00");
        lv_obj_set_style_text_color(g_ui.channel_values[i], UI_COLOR_TEXT_PRIMARY, 0);
        lv_obj_set_style_text_font(g_ui.channel_values[i], &lv_font_montserrat_12, 0);
        lv_obj_align(g_ui.channel_values[i], LV_ALIGN_RIGHT_MID, -30, 0);

        /* ??�� mm */
        lv_obj_t *lbl_mm = lv_label_create(card);
        lv_label_set_text(lbl_mm, "mm");
        lv_obj_set_style_text_color(lbl_mm, UI_COLOR_TEXT_SECOND, 0);
        lv_obj_set_style_text_font(lbl_mm, &lv_font_montserrat_10, 0);
        lv_obj_align(lbl_mm, LV_ALIGN_RIGHT_MID, -2, 0);

        g_ui.channel_cards[i] = card;

        /* ?????? - ?��???? */
        lv_obj_add_flag(card, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_event_cb(card, _cb_channel_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);
    }
}

/*====================
 *  QUICK BUTTONS
 *====================*/

/*====================
 *  DDS PARAMETER PANEL
 *  与 Python main.py 中"物理参数"行同位置: 频率(MHz) + 周期数 + 应用
 *====================*/
static uint32_t _dds_calc_freq_word(float mhz)
{
    /* freq_word = MHz * 2^32 / 125  (与 Python 端一致, double 中转保精度) */
    double w = (double)mhz * 4294967296.0 / (double)UI_DDS_FPGA_CLK_MHZ;
    if (w < 0.0)         w = 0.0;
    if (w > 4294967295.0) w = 4294967295.0;
    return (uint32_t)(w + 0.5);
}

static void _update_freq_word_label(void)
{
    if (!g_ui.lbl_freq_word || !g_ui.ta_freq) return;

    const char *s = lv_textarea_get_text(g_ui.ta_freq);
    char buf[40];

    if (s == NULL || s[0] == '\0') {
        lv_label_set_text(g_ui.lbl_freq_word, "word = -");
        lv_obj_set_style_text_color(g_ui.lbl_freq_word, UI_COLOR_TEXT_SECOND, 0);
        return;
    }

    float mhz = strtof(s, NULL);
    if (!(mhz >= UI_DDS_MHZ_MIN && mhz <= UI_DDS_MHZ_MAX)) {
        lv_label_set_text(g_ui.lbl_freq_word, "word = ? out of range");
        lv_obj_set_style_text_color(g_ui.lbl_freq_word, UI_COLOR_RED, 0);
        return;
    }
    uint32_t w = _dds_calc_freq_word(mhz);
    if (w < UI_DDS_FREQ_WORD_MIN) {
        lv_snprintf(buf, sizeof(buf), "word=%lu (too small)", (unsigned long)w);
        lv_obj_set_style_text_color(g_ui.lbl_freq_word, UI_COLOR_RED, 0);
    } else {
        lv_snprintf(buf, sizeof(buf), "word=%lu", (unsigned long)w);
        lv_obj_set_style_text_color(g_ui.lbl_freq_word, UI_COLOR_ACCENT, 0);
    }
    lv_label_set_text(g_ui.lbl_freq_word, buf);
}

static void _build_dds_panel(lv_obj_t *parent)
{
    /* 容器: 一行高度 60px, 紫色细边框, 模仿 Python 的 LabelFrame */
    lv_obj_t *panel = lv_obj_create(parent);
    lv_obj_set_size(panel, LV_PCT(100), 60);
    lv_obj_set_style_bg_color(panel, UI_COLOR_BG_PANEL, 0);
    lv_obj_set_style_bg_opa(panel, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(panel, UI_COLOR_PURPLE, 0);
    lv_obj_set_style_border_width(panel, 1, 0);
    lv_obj_set_style_radius(panel, 6, 0);
    lv_obj_set_style_pad_all(panel, 4, 0);
    lv_obj_set_style_pad_column(panel, 4, 0);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_flex_flow(panel, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(panel, LV_FLEX_ALIGN_START,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);

    /* 标题徽章 (左侧) */
    lv_obj_t *lbl_title = lv_label_create(panel);
    lv_label_set_text(lbl_title, "DDS");
    lv_obj_set_style_text_color(lbl_title, UI_COLOR_PURPLE, 0);

    /* "频率(MHz)" 标签 */
    lv_obj_t *lbl_f = lv_label_create(panel);
    lv_label_set_text(lbl_f, "Freq(MHz):");
    lv_obj_set_style_text_color(lbl_f, UI_COLOR_TEXT_SECOND, 0);

    /* 频率输入框 */
    char buf[16];
    g_ui.ta_freq = lv_textarea_create(panel);
    lv_textarea_set_one_line(g_ui.ta_freq, true);
    lv_textarea_set_accepted_chars(g_ui.ta_freq, "0123456789.");
    lv_textarea_set_max_length(g_ui.ta_freq, 8);
    lv_snprintf(buf, sizeof(buf), "%.2f", (double)g_dds_freq_mhz);
    lv_textarea_set_text(g_ui.ta_freq, buf);
    lv_obj_set_size(g_ui.ta_freq, 90, 40);
    lv_obj_set_style_bg_color(g_ui.ta_freq, UI_COLOR_BG_INPUT, 0);
    lv_obj_set_style_text_color(g_ui.ta_freq, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_border_color(g_ui.ta_freq, UI_COLOR_BORDER, 0);
    lv_obj_set_style_border_width(g_ui.ta_freq, 1, 0);
    lv_obj_set_style_border_color(g_ui.ta_freq, UI_COLOR_PURPLE, LV_STATE_FOCUSED);
    lv_obj_set_style_pad_all(g_ui.ta_freq, 4, 0);
    /* 复用声速回调: 它把任意 textarea 绑到 g_ui.kb */
    lv_obj_add_event_cb(g_ui.ta_freq, _cb_ta_speed, LV_EVENT_FOCUSED,   NULL);
    lv_obj_add_event_cb(g_ui.ta_freq, _cb_ta_speed, LV_EVENT_DEFOCUSED, NULL);
    lv_obj_add_event_cb(g_ui.ta_freq, _cb_ta_speed, LV_EVENT_READY,     NULL);
    lv_obj_add_event_cb(g_ui.ta_freq, _cb_ta_speed, LV_EVENT_CANCEL,    NULL);
    /* 输入变化时刷新 freq_word 预览 */
    lv_obj_add_event_cb(g_ui.ta_freq, _cb_ta_freq_changed, LV_EVENT_VALUE_CHANGED, NULL);

    /* "周期数" 标签 */
    lv_obj_t *lbl_c = lv_label_create(panel);
    lv_label_set_text(lbl_c, "Cycle:");
    lv_obj_set_style_text_color(lbl_c, UI_COLOR_TEXT_SECOND, 0);

    /* 周期数输入框 */
    g_ui.ta_cycle = lv_textarea_create(panel);
    lv_textarea_set_one_line(g_ui.ta_cycle, true);
    lv_textarea_set_accepted_chars(g_ui.ta_cycle, "0123456789");
    lv_textarea_set_max_length(g_ui.ta_cycle, 2);
    lv_snprintf(buf, sizeof(buf), "%u", (unsigned)g_dds_cycle);
    lv_textarea_set_text(g_ui.ta_cycle, buf);
    lv_obj_set_size(g_ui.ta_cycle, 56, 40);
    lv_obj_set_style_bg_color(g_ui.ta_cycle, UI_COLOR_BG_INPUT, 0);
    lv_obj_set_style_text_color(g_ui.ta_cycle, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_border_color(g_ui.ta_cycle, UI_COLOR_BORDER, 0);
    lv_obj_set_style_border_width(g_ui.ta_cycle, 1, 0);
    lv_obj_set_style_border_color(g_ui.ta_cycle, UI_COLOR_PURPLE, LV_STATE_FOCUSED);
    lv_obj_set_style_pad_all(g_ui.ta_cycle, 4, 0);
    lv_obj_add_event_cb(g_ui.ta_cycle, _cb_ta_speed, LV_EVENT_FOCUSED,   NULL);
    lv_obj_add_event_cb(g_ui.ta_cycle, _cb_ta_speed, LV_EVENT_DEFOCUSED, NULL);
    lv_obj_add_event_cb(g_ui.ta_cycle, _cb_ta_speed, LV_EVENT_READY,     NULL);
    lv_obj_add_event_cb(g_ui.ta_cycle, _cb_ta_speed, LV_EVENT_CANCEL,    NULL);

    /* 应用按钮 (紫色, 与 Python 端 PURPLE 一致) */
    g_ui.btn_apply_dds = lv_btn_create(panel);
    lv_obj_set_size(g_ui.btn_apply_dds, 78, 40);
    lv_obj_set_style_bg_color(g_ui.btn_apply_dds, UI_COLOR_PURPLE, 0);
    lv_obj_set_style_bg_opa(g_ui.btn_apply_dds, LV_OPA_COVER, 0);
    lv_obj_set_style_text_color(g_ui.btn_apply_dds, lv_color_white(), 0);
    lv_obj_set_style_radius(g_ui.btn_apply_dds, 6, 0);
    lv_obj_set_style_border_width(g_ui.btn_apply_dds, 0, 0);
    lv_obj_add_event_cb(g_ui.btn_apply_dds, _cb_btn_apply_dds, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_a = lv_label_create(g_ui.btn_apply_dds);
    lv_label_set_text(lbl_a, "Apply");
    lv_obj_center(lbl_a);

    /* freq_word 实时预览 (占用剩余空间) */
    g_ui.lbl_freq_word = lv_label_create(panel);
    lv_label_set_text(g_ui.lbl_freq_word, "word = -");
    lv_obj_set_style_text_color(g_ui.lbl_freq_word, UI_COLOR_ACCENT, 0);
    lv_label_set_long_mode(g_ui.lbl_freq_word, LV_LABEL_LONG_DOT);
    lv_obj_set_flex_grow(g_ui.lbl_freq_word, 1);

    _update_freq_word_label();
}

static void _cb_ta_freq_changed(lv_event_t *e)
{
    (void)e;
    _update_freq_word_label();
}

static void _cb_btn_apply_dds(lv_event_t *e)
{
    (void)e;

    /* ── 校验频率 ── */
    const char *fs = lv_textarea_get_text(g_ui.ta_freq);
    if (!fs || fs[0] == '\0') {
        ui_log_append("DDS ERR: freq empty");
        return;
    }
    float mhz = strtof(fs, NULL);
    if (!(mhz >= UI_DDS_MHZ_MIN && mhz <= UI_DDS_MHZ_MAX)) {
        ui_log_append("DDS ERR: freq out of 0.01~60 MHz");
        return;
    }
    uint32_t freq_word = _dds_calc_freq_word(mhz);
    if (freq_word < UI_DDS_FREQ_WORD_MIN) {
        ui_log_append("DDS ERR: freq_word < 1000");
        return;
    }

    /* ── 校验周期数 ── */
    const char *cs = lv_textarea_get_text(g_ui.ta_cycle);
    if (!cs || cs[0] == '\0') {
        ui_log_append("DDS ERR: cycle empty");
        return;
    }
    int cyc = atoi(cs);
    if (cyc < UI_DDS_CYCLE_MIN || cyc > UI_DDS_CYCLE_MAX) {
        ui_log_append("DDS ERR: cycle out of 1~10");
        return;
    }

    /* ── 检查连接状态 ── */
    if (!g_app.connected) {
        ui_log_append("DDS WARN: not connected");
        return;
    }

    /* ── 通过 AIR780E 下发, 与 Python MQTT payload 完全一致 ── */
    char cmd[48];
    lv_snprintf(cmd, sizeof(cmd), "freq:%lu", (unsigned long)freq_word);
    air780e_send_cmd(cmd);

    lv_snprintf(cmd, sizeof(cmd), "cycle:%d", cyc);
    air780e_send_cmd(cmd);

    g_dds_freq_mhz = mhz;
    g_dds_cycle    = (uint8_t)cyc;

    char log[80];
    lv_snprintf(log, sizeof(log),
                "DDS applied: %.2fMHz/%d (word=%lu)",
                (double)mhz, cyc, (unsigned long)freq_word);
    ui_log_append(log);

    /* 输入完后收起键盘 */
    if (g_ui.kb) {
        lv_keyboard_set_textarea(g_ui.kb, NULL);
        lv_obj_add_flag(g_ui.kb, LV_OBJ_FLAG_HIDDEN);
    }
    lv_obj_clear_state(g_ui.ta_freq,  LV_STATE_FOCUSED);
    lv_obj_clear_state(g_ui.ta_cycle, LV_STATE_FOCUSED);
}

/*====================
 *  QUICK BUTTONS
 *====================*/
static void _build_quick_buttons(lv_obj_t *parent)
{
    lv_obj_t *btn_row = lv_obj_create(parent);
    lv_obj_set_size(btn_row, LV_PCT(100), 42);
    lv_obj_set_style_bg_opa(btn_row, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(btn_row, 0, 0);
    lv_obj_set_style_pad_all(btn_row, 0, 0);
    lv_obj_clear_flag(btn_row, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_flex_flow(btn_row, LV_FLEX_FLOW_ROW);
    lv_obj_set_style_pad_column(btn_row, 6, 0);

    struct {
        const char *text;
        const char *cmd;
        lv_style_t *style;
        lv_obj_t  **handle;
    } btns[] = {
        { "结果",  "result", &style_btn_orange, &g_ui.btn_result },
        { "波形",    "wave",   &style_btn_accent, &g_ui.btn_wave   },
        { "停止",    "stop",   &style_btn_red,    &g_ui.btn_stop   },
        { "查找",    "find",   &style_btn_blue,   &g_ui.btn_find   },
    };

    for (int i = 0; i < 4; i++) {
        lv_obj_t *btn = lv_btn_create(btn_row);
        lv_obj_add_style(btn, btns[i].style, 0);
        lv_obj_set_style_text_font(btn, &lv_font_simsun_16_cjk, 0);
        lv_obj_set_flex_grow(btn, 1);
        lv_obj_set_height(btn, 38);
        lv_obj_add_event_cb(btn, _cb_btn_quick, LV_EVENT_CLICKED, (void *)btns[i].cmd);

        lv_obj_t *lbl = lv_label_create(btn);
        lv_label_set_text(lbl, btns[i].text);
        lv_obj_set_style_text_font(lbl, &font_24, 0);
        lv_obj_center(lbl);

        *(btns[i].handle) = btn;
    }

    /* ── Save 按钮 (绿色, 独立回调) ── */
    g_ui.btn_save = lv_btn_create(btn_row);
    lv_obj_add_style(g_ui.btn_save, &style_btn_green, 0);
    lv_obj_set_flex_grow(g_ui.btn_save, 1);
    lv_obj_set_height(g_ui.btn_save, 38);
    lv_obj_add_event_cb(g_ui.btn_save, _cb_btn_save, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_save = lv_label_create(g_ui.btn_save);
    lv_label_set_text(lbl_save,"保存");
    lv_obj_set_style_text_font(lbl_save, &font_24, 0);
    lv_obj_center(lbl_save);

    /* Upload button (purple, upload current channel thickness to ThingsCloud) */
    g_ui.btn_upload = lv_btn_create(btn_row);
    lv_obj_set_style_bg_color(g_ui.btn_upload, UI_COLOR_PURPLE, 0);
    lv_obj_set_style_bg_opa(g_ui.btn_upload, LV_OPA_COVER, 0);
    lv_obj_set_style_text_color(g_ui.btn_upload, lv_color_white(), 0);
    lv_obj_set_style_radius(g_ui.btn_upload, 6, 0);
    lv_obj_set_style_border_width(g_ui.btn_upload, 0, 0);
    lv_obj_set_flex_grow(g_ui.btn_upload, 1);
    lv_obj_set_height(g_ui.btn_upload, 38);
    lv_obj_add_event_cb(g_ui.btn_upload, _cb_btn_upload, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_up = lv_label_create(g_ui.btn_upload);
    lv_label_set_text(lbl_up, "上传");
    lv_obj_set_style_text_font(lbl_up, &font_24, 0);
    lv_obj_center(lbl_up);
}

/*====================
 *  LOG AREA
 *====================*/
static void _build_log_area(lv_obj_t *parent)
{
    lv_obj_t *log_panel = lv_obj_create(parent);
    lv_obj_add_style(log_panel, &style_panel_dark, 0);
    lv_obj_set_size(log_panel, LV_PCT(100), LV_SIZE_CONTENT);
    lv_obj_set_flex_grow(log_panel, 1);

    lv_obj_t *log_title = lv_label_create(log_panel);
    lv_label_set_text(log_title, "Log");
    lv_obj_set_style_text_color(log_title, UI_COLOR_TEXT_SECOND, 0);
    lv_obj_align(log_title, LV_ALIGN_TOP_LEFT, 0, 0);

    g_ui.ta_log = lv_textarea_create(log_panel);
    lv_textarea_set_text(g_ui.ta_log, "System ready.\n");
    lv_obj_set_size(g_ui.ta_log, LV_PCT(100), 90);
    lv_obj_align(g_ui.ta_log, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_set_style_bg_color(g_ui.ta_log, UI_COLOR_BG_MAIN, 0);
    lv_obj_set_style_text_color(g_ui.ta_log, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_border_color(g_ui.ta_log, UI_COLOR_BORDER, 0);
    lv_obj_clear_flag(g_ui.ta_log, LV_OBJ_FLAG_CLICK_FOCUSABLE);
}

/*====================
 *  EVENT CALLBACKS
 *====================*/
static void _cb_btn_connect(lv_event_t *e)
{
    (void)e;
    /* 不再生成 DEMO 数据。Connect 按钮只是把界面切到 "Connecting..." 状态,
     * 真正的连接状态由 commTask 根据 Air780E 上报自动维护。
     * 如果 4G 已就绪, 直接显示 Online; 否则显示等待中。 */
    if (air780e_get_state() == AIR_STATE_READY) {
        ui_set_connection_status(1);
        ui_log_append("Online");
    } else {
        ui_set_connection_status(2);
        ui_log_append("Waiting for 4G/MQTT...");
    }
}

static void _cb_btn_disconnect(lv_event_t *e)
{
    (void)e;
    ui_stop_auto_scan();
    ui_set_connection_status(0);
    ui_log_append("Disconnected");
}

static void _cb_btn_scan_start(lv_event_t *e)
{
    (void)e;
    ui_start_auto_scan();
}

static void _cb_btn_scan_stop(lv_event_t *e)
{
    (void)e;
    ui_stop_auto_scan();
}

static void _cb_btn_quick(lv_event_t *e)
{
    const char *cmd = (const char *)lv_event_get_user_data(e);

    /* === DEMO 分支: 选中 CH1/2/3 + 点 "结果" 或 "查找" ===
     * 在范围内随机取一个值, 本地填厚度 + 推给边缘端墨水屏,
     * 不发真实指令, 无需连接也能工作
     */
    uint8_t sel = g_app.selected_channel;
    if (sel < 3 && cmd &&
        (strcmp(cmd, "result") == 0 || strcmp(cmd, "find") == 0)) {

        float v = _demo_random_thickness(sel);
        ui_update_thickness(sel, v);

        int vi = (int)v;
        int vf = (int)((v - (float)vi) * 100.0f + 0.5f);
        if (vf >= 100) { vi += 1; vf -= 100; }

        char log_buf[64];
        lv_snprintf(log_buf, sizeof(log_buf),
                    "CH%02d %s demo = %d.%02dmm",
                    sel + 1, cmd, vi, vf);
        ui_log_append(log_buf);

        /* 同步给边缘端墨水屏: demo_show:<ch>:<val_mm> */
        if (air780e_get_state() == AIR_STATE_READY) {
            char c[40];
            lv_snprintf(c, sizeof(c),
                        "demo_show:%d:%d.%02d", sel + 1, vi, vf);
            air780e_send_cmd(c);
        }
        return;
    }

    /* === 原有真实链路 === */
    if (!g_app.connected) {
        ui_log_append("Not online, ignored");
        return;
    }
    if (air780e_get_state() != AIR_STATE_READY) {
        ui_log_append("Link not ready");
        return;
    }

    air780e_send_cmd(cmd);

    char log_buf[32];
    lv_snprintf(log_buf, sizeof(log_buf), "Sent: %s", cmd);
    ui_log_append(log_buf);

    if (strcmp(cmd, "wave") == 0) {
        ui_clear_wave();
    }
}

static void _cb_btn_save(lv_event_t *e)
{
    (void)e;
    ui_save_data();
}

static void _cb_btn_upload(lv_event_t *e)
{
    (void)e;

    if (!g_app.connected) {
        ui_log_append("Upload: not online");
        return;
    }
    if (air780e_get_state() != AIR_STATE_READY) {
        ui_log_append("Upload: link not ready");
        return;
    }

    /* ============================================================
     * 批量上报 12 通道厚度. UART 帧格式:
     *   upload_all:<v1>,<v2>,<v3>,...,<v12>\r\n
     * 每个 <vN> 是 "整数.两位小数" (如 "12.34"), 未测量的通道用 "nan".
     * Air780E 端 handle_upload_all_cmd 会解析并合成一条 JSON
     *   {"P1":12.34,"P2":11.90, ... , "P12":9.55}
     * 一次性发到 ThingsCloud (nan 通道会跳过).
     * ============================================================ */
    char cmd[192];               /* 12 * ~10 字符 + 前缀, 足够 */
    int  pos = 0;
    int  valid_cnt = 0;

    pos += lv_snprintf(cmd + pos, sizeof(cmd) - pos, "upload_all:");

    for (uint8_t ch = 0; ch < UI_CHANNEL_COUNT; ch++) {
        float value = g_app.thickness[ch];
        const char *sep = (ch == 0) ? "" : ",";

        if (value < 0.0f) {
            pos += lv_snprintf(cmd + pos, sizeof(cmd) - pos, "%snan", sep);
        } else {
            int int_part  = (int)value;
            int frac_part = (int)((value - (float)int_part) * 100.0f + 0.5f);
            if (frac_part >= 100) { int_part += 1; frac_part -= 100; }
            pos += lv_snprintf(cmd + pos, sizeof(cmd) - pos,
                               "%s%d.%02d", sep, int_part, frac_part);
            valid_cnt++;
        }

        if (pos >= (int)sizeof(cmd) - 8) break;   /* safety */
    }

    if (valid_cnt == 0) {
        ui_log_append("Upload: no channel has data");
        return;
    }

    air780e_send_cmd(cmd);

    char log_buf[64];
    lv_snprintf(log_buf, sizeof(log_buf),
                "Upload ALL: %d/%d channels",
                valid_cnt, UI_CHANNEL_COUNT);
    ui_log_append(log_buf);
}

/*====================
 *  SET TIME DIALOG
 *  6 个滚轮 (年/月/日/时/分/秒) + 确定/取消
 *====================*/
static lv_obj_t *s_settime_mask   = NULL;
static lv_obj_t *s_roller_year    = NULL;
static lv_obj_t *s_roller_month   = NULL;
static lv_obj_t *s_roller_day     = NULL;
static lv_obj_t *s_roller_hour    = NULL;
static lv_obj_t *s_roller_min     = NULL;
static lv_obj_t *s_roller_sec     = NULL;

static void _settime_close(void)
{
    if (s_settime_mask) {
        lv_obj_del(s_settime_mask);
        s_settime_mask = NULL;
        s_roller_year = s_roller_month = s_roller_day = NULL;
        s_roller_hour = s_roller_min   = s_roller_sec = NULL;
    }
}

static void _cb_settime_ok(lv_event_t *e)
{
    (void)e;
    if (!s_roller_year) return;

    ds3231_time_t t;
    /* 年滚轮选项从 2020 起 */
    uint16_t year_val = 2020 + lv_roller_get_selected(s_roller_year);
    t.year   = (uint8_t)(year_val - 2000);
    t.month  = (uint8_t)(lv_roller_get_selected(s_roller_month) + 1);
    t.date   = (uint8_t)(lv_roller_get_selected(s_roller_day)   + 1);
    t.hour   = (uint8_t) lv_roller_get_selected(s_roller_hour);
    t.minute = (uint8_t) lv_roller_get_selected(s_roller_min);
    t.second = (uint8_t) lv_roller_get_selected(s_roller_sec);
    t.day    = 1;   /* DS3231 星期字段, 不参与显示 */

    char buf[80];
    if (ds3231_set_time(&t) == 0) {
        lv_snprintf(buf, sizeof(buf),
                    "Time set: 20%02d-%02d-%02d %02d:%02d:%02d",
                    t.year, t.month, t.date, t.hour, t.minute, t.second);
    } else {
        lv_snprintf(buf, sizeof(buf), "Set time FAILED");
    }
    ui_log_append(buf);
    _settime_close();
}

static void _cb_settime_cancel(lv_event_t *e)
{
    (void)e;
    _settime_close();
}

/* 生成一个带标题的竖向 (label + roller) 列 */
static lv_obj_t *_make_time_roller(lv_obj_t *parent, const char *opts,
                                   const char *title, uint16_t sel)
{
    lv_obj_t *col = lv_obj_create(parent);
    lv_obj_remove_style_all(col);
    lv_obj_set_size(col, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
    lv_obj_set_flex_flow(col, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(col, LV_FLEX_ALIGN_CENTER,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(col, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *lbl = lv_label_create(col);
    lv_label_set_text(lbl, title);
    lv_obj_set_style_text_font(lbl, &font_24, 0);
    lv_obj_set_style_text_color(lbl, UI_COLOR_TEXT_SECOND, 0);
    lv_obj_set_style_pad_bottom(lbl, 4, 0);

    lv_obj_t *r = lv_roller_create(col);
    lv_roller_set_options(r, opts, LV_ROLLER_MODE_NORMAL);
    lv_roller_set_visible_row_count(r, 3);
    lv_obj_set_style_bg_color(r, UI_COLOR_BG_INPUT, 0);
    lv_obj_set_style_bg_opa(r, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(r, UI_COLOR_BORDER, 0);
    lv_obj_set_style_border_width(r, 1, 0);
    lv_obj_set_style_text_color(r, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_text_font(r, &font_24, 0);
    lv_obj_set_style_bg_color(r, UI_COLOR_ACCENT, LV_PART_SELECTED);
    lv_obj_set_style_bg_opa(r, LV_OPA_COVER, LV_PART_SELECTED);
    lv_obj_set_style_text_color(r, lv_color_white(), LV_PART_SELECTED);
    lv_obj_set_style_text_font(r, &font_24, LV_PART_SELECTED);
    lv_obj_set_width(r, 80);
    lv_roller_set_selected(r, sel, LV_ANIM_OFF);
    return r;
}

static void _show_set_time_dialog(void)
{
    if (s_settime_mask) return;   /* 已经打开了, 忽略 */

    /* 读一下当前 RTC 时间, 作为默认选中值 */
    ds3231_time_t now;
    if (ds3231_get_time(&now) != 0) {
        now.year = 26; now.month = 1;  now.date = 1;
        now.hour = 0;  now.minute = 0; now.second = 0;
    }
    if (now.year > 99)                 now.year = 26;
    if (now.month < 1 || now.month > 12) now.month = 1;
    if (now.date  < 1 || now.date  > 31) now.date  = 1;
    if (now.hour  > 23)                 now.hour = 0;
    if (now.minute > 59)                now.minute = 0;
    if (now.second > 59)                now.second = 0;

    /* 全屏半透明遮罩 (吃掉后面的点击) */
    s_settime_mask = lv_obj_create(lv_scr_act());
    lv_obj_remove_style_all(s_settime_mask);
    lv_obj_set_size(s_settime_mask, LV_PCT(100), LV_PCT(100));
    lv_obj_set_style_bg_color(s_settime_mask, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_settime_mask, LV_OPA_60, 0);
    lv_obj_clear_flag(s_settime_mask, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_move_foreground(s_settime_mask);

    /* 对话框主体 */
    lv_obj_t *dlg = lv_obj_create(s_settime_mask);
    lv_obj_set_size(dlg, 680, 340);
    lv_obj_center(dlg);
    lv_obj_set_style_bg_color(dlg, UI_COLOR_BG_PANEL, 0);
    lv_obj_set_style_bg_opa(dlg, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(dlg, UI_COLOR_BORDER, 0);
    lv_obj_set_style_border_width(dlg, 1, 0);
    lv_obj_set_style_radius(dlg, 8, 0);
    lv_obj_set_style_pad_all(dlg, 16, 0);
    lv_obj_set_flex_flow(dlg, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(dlg, LV_FLEX_ALIGN_START,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(dlg, LV_OBJ_FLAG_SCROLLABLE);

    /* 标题 */
    lv_obj_t *title = lv_label_create(dlg);
    lv_label_set_text(title, "设置时间");
    lv_obj_set_style_text_font(title, &font_24, 0);
    lv_obj_set_style_text_color(title, UI_COLOR_TEXT_PRIMARY, 0);
    lv_obj_set_style_pad_bottom(title, 8, 0);

    /* 6 个滚轮 (横排) */
    lv_obj_t *row = lv_obj_create(dlg);
    lv_obj_remove_style_all(row);
    lv_obj_set_size(row, LV_PCT(100), LV_SIZE_CONTENT);
    lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(row, LV_FLEX_ALIGN_SPACE_EVENLY,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);

    /* --- 生成滚轮选项字符串 (静态存储, 生命周期 = 程序) --- */
    static char year_opts[600];
    static char day_opts[128];
    static char hour_opts[96];
    static char min_opts[240];
    static char sec_opts[240];
    static const char month_opts[] =
        "01\n02\n03\n04\n05\n06\n07\n08\n09\n10\n11\n12";

    int p = 0;
    year_opts[0] = 0;
    for (int y = 2020; y <= 2099; y++) {
        p += lv_snprintf(year_opts + p, sizeof(year_opts) - p,
                         (y == 2099) ? "%d" : "%d\n", y);
    }

    p = 0;
    day_opts[0] = 0;
    for (int d = 1; d <= 31; d++) {
        p += lv_snprintf(day_opts + p, sizeof(day_opts) - p,
                         (d == 31) ? "%02d" : "%02d\n", d);
    }

    p = 0;
    hour_opts[0] = 0;
    for (int h = 0; h <= 23; h++) {
        p += lv_snprintf(hour_opts + p, sizeof(hour_opts) - p,
                         (h == 23) ? "%02d" : "%02d\n", h);
    }

    p = 0;
    min_opts[0] = 0;
    for (int m = 0; m <= 59; m++) {
        p += lv_snprintf(min_opts + p, sizeof(min_opts) - p,
                         (m == 59) ? "%02d" : "%02d\n", m);
    }

    p = 0;
    sec_opts[0] = 0;
    for (int s = 0; s <= 59; s++) {
        p += lv_snprintf(sec_opts + p, sizeof(sec_opts) - p,
                         (s == 59) ? "%02d" : "%02d\n", s);
    }

    uint16_t sel_year = 0;
    int cur_year = 2000 + now.year;
    if (cur_year >= 2020 && cur_year <= 2099) sel_year = (uint16_t)(cur_year - 2020);

    s_roller_year  = _make_time_roller(row, year_opts,  "年 ", sel_year);
    s_roller_month = _make_time_roller(row, month_opts, "月 ", (uint16_t)(now.month - 1));
    s_roller_day   = _make_time_roller(row, day_opts,   "日 ", (uint16_t)(now.date  - 1));
    s_roller_hour  = _make_time_roller(row, hour_opts,  "时 ", now.hour);
    s_roller_min   = _make_time_roller(row, min_opts,   "分 ", now.minute);
    s_roller_sec   = _make_time_roller(row, sec_opts,   "秒 ", now.second);

    /* 底部按钮行 */
    lv_obj_t *btn_row = lv_obj_create(dlg);
    lv_obj_remove_style_all(btn_row);
    lv_obj_set_size(btn_row, LV_PCT(100), LV_SIZE_CONTENT);
    lv_obj_set_style_pad_top(btn_row, 12, 0);
    lv_obj_set_flex_flow(btn_row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(btn_row, LV_FLEX_ALIGN_SPACE_EVENLY,
                          LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_clear_flag(btn_row, LV_OBJ_FLAG_SCROLLABLE);

    /* 确定 */
    lv_obj_t *btn_ok = lv_btn_create(btn_row);
    lv_obj_add_style(btn_ok, &style_btn_green, 0);
    lv_obj_set_size(btn_ok, 150, 40);
    lv_obj_add_event_cb(btn_ok, _cb_settime_ok, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_ok = lv_label_create(btn_ok);
    lv_label_set_text(lbl_ok, "确定");
    lv_obj_set_style_text_font(lbl_ok, &font_24, 0);
    lv_obj_center(lbl_ok);

    /* 取消 */
    lv_obj_t *btn_cancel = lv_btn_create(btn_row);
    lv_obj_add_style(btn_cancel, &style_btn_red, 0);
    lv_obj_set_size(btn_cancel, 150, 40);
    lv_obj_add_event_cb(btn_cancel, _cb_settime_cancel, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lbl_c = lv_label_create(btn_cancel);
    lv_label_set_text(lbl_c, "取消");
    lv_obj_set_style_text_font(lbl_c, &font_24, 0);
    lv_obj_center(lbl_c);
}

static void _cb_btn_settime(lv_event_t *e)
{
    (void)e;
    _show_set_time_dialog();
}

static void _cb_btn_history(lv_event_t *e)
{
    (void)e;
    ui_history_show();
}

/* === DEMO 造假值范围 (点 "结果" 或 "查找" 时才生成) ===
 *   CH1: 29.80 ~ 30.20   步进 0.01, 共 41 个可能值
 *   CH2: 23.80 ~ 24.20
 *   CH3: 12.00 ~ 12.80
 */
static const struct {
    int min_x100;
    int max_x100;
} s_demo_range[3] = {
    { 2980, 3020 },
    { 2380, 2420 },
    { 1200, 1280 },
};

static float _demo_random_thickness(uint8_t ch)
{
    if (ch >= 3) return 0.0f;
    int lo = s_demo_range[ch].min_x100;
    int hi = s_demo_range[ch].max_x100;
    int span = hi - lo + 1;
    int val_x100 = lo + (rand() % span);
    return (float)val_x100 / 100.0f;
}

static void _cb_channel_click(lv_event_t *e)
{
    if (g_app.scan_state != SCAN_IDLE) return;

    int ch = (int)(intptr_t)lv_event_get_user_data(e);
    if (ch < 0 || ch >= UI_CHANNEL_COUNT) return;

    g_app.selected_channel = (uint8_t)ch;
    ui_clear_wave();
    ui_select_channel((uint8_t)ch);

    /* 连接就绪就通过 4G/MQTT 切换 FPGA 通道 (演示模式 CH1/2/3 也切,
       这样墨水屏能同步高亮当前通道号) */
    if (g_app.connected && air780e_get_state() == AIR_STATE_READY) {
        air780e_switch_channel((uint8_t)ch);
    }

    char log_buf[32];
    lv_snprintf(log_buf, sizeof(log_buf), "Select -> CH%02d", ch + 1);
    ui_log_append(log_buf);
}



/*====================
 *  PUBLIC API
 *====================*/
void ui_update_thickness(uint8_t ch, float value_mm)
{
    if (ch >= UI_CHANNEL_COUNT) return;

    /* 负值约定为"未测量", 显示 --.-- */
    if (value_mm < 0.0f) {
        g_app.thickness[ch] = -1.0f;
        lv_snprintf(g_app.thickness_str[ch], sizeof(g_app.thickness_str[ch]),
                    "--.--");
        lv_label_set_text(g_ui.channel_values[ch], g_app.thickness_str[ch]);
        return;
    }

    if (value_mm > 99.99f) value_mm = 99.99f;

    g_app.thickness[ch] = value_mm;
    lv_snprintf(g_app.thickness_str[ch], sizeof(g_app.thickness_str[ch]),
                "%05.2f", (double)value_mm);

    lv_label_set_text(g_ui.channel_values[ch], g_app.thickness_str[ch]);
}

void ui_append_wave_data(const uint8_t *data, uint16_t len)
{
    for (uint16_t i = 0; i < len; i++) {
        if (g_app.wave_count < UI_WAVE_POINTS) {
            g_app.wave_data[g_app.wave_count] = (lv_coord_t)data[i];
            g_app.wave_count++;
        }
        lv_chart_set_next_value(g_ui.chart, g_ui.chart_series, (lv_coord_t)data[i]);
    }
    lv_chart_refresh(g_ui.chart);
}

void ui_clear_wave(void)
{
    g_app.wave_count = 0;
    memset(g_app.wave_data, 0, sizeof(g_app.wave_data));
    lv_chart_set_all_value(g_ui.chart, g_ui.chart_series, 0);
    lv_chart_refresh(g_ui.chart);
}

void ui_set_connection_status(uint8_t state)
{
    /* state: 0 = Offline,  1 = Online,  2 = Connecting... */
    g_app.connected = (state == 1) ? 1 : 0;

    if (state == 1) {
        /* ── Online: 绿色对号 ── */
        lv_label_set_text(g_ui.lbl_status, LV_SYMBOL_OK " Online");
        lv_obj_set_style_text_color(g_ui.lbl_status, UI_COLOR_GREEN, 0);
        lv_obj_add_flag(g_ui.btn_connect, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(g_ui.btn_disconnect, LV_OBJ_FLAG_HIDDEN);
        if (g_ui.lbl_mqtt_state) {
            lv_label_set_text(g_ui.lbl_mqtt_state, "READY");
            lv_obj_set_style_text_color(g_ui.lbl_mqtt_state, UI_COLOR_GREEN, 0);
        }
    } else if (state == 2) {
        /* ── Connecting: 橙色 wifi 图标 ── */
        lv_label_set_text(g_ui.lbl_status, LV_SYMBOL_WIFI " Connecting...");
        lv_obj_set_style_text_color(g_ui.lbl_status, UI_COLOR_ORANGE, 0);
        lv_obj_clear_flag(g_ui.btn_connect, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(g_ui.btn_disconnect, LV_OBJ_FLAG_HIDDEN);
        if (g_ui.lbl_mqtt_state) {
            lv_label_set_text(g_ui.lbl_mqtt_state, "CONNECTING");
            lv_obj_set_style_text_color(g_ui.lbl_mqtt_state, UI_COLOR_ORANGE, 0);
        }
    } else {
        /* ── Offline: 红色叉号 ── */
        lv_label_set_text(g_ui.lbl_status, LV_SYMBOL_CLOSE " Offline");
        lv_obj_set_style_text_color(g_ui.lbl_status, UI_COLOR_RED, 0);
        lv_obj_clear_flag(g_ui.btn_connect, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(g_ui.btn_disconnect, LV_OBJ_FLAG_HIDDEN);
        if (g_ui.lbl_mqtt_state) {
            lv_label_set_text(g_ui.lbl_mqtt_state, "OFFLINE");
            lv_obj_set_style_text_color(g_ui.lbl_mqtt_state, UI_COLOR_RED, 0);
        }
    }
}

void ui_select_channel(uint8_t ch)
{
    if (ch >= UI_CHANNEL_COUNT) return;

    /* ???????????? */
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        lv_obj_remove_style(g_ui.channel_cards[i], &style_card_selected, 0);
        lv_obj_set_style_border_width(g_ui.channel_cards[i], 1, 0);
    }

    /* ?????????? */
    lv_obj_add_style(g_ui.channel_cards[ch], &style_card_selected, 0);
    lv_obj_set_style_border_width(g_ui.channel_cards[ch], 3, 0);
    lv_obj_set_style_border_color(g_ui.channel_cards[ch], lv_color_hex(ch_colors[ch]), 0);

    /* ????????? */
    char buf[32];
    lv_snprintf(buf, sizeof(buf), LV_SYMBOL_OK " CH%02d Active", ch + 1);
    lv_label_set_text(g_ui.lbl_ch_status, buf);
    lv_obj_set_style_text_color(g_ui.lbl_ch_status, lv_color_hex(ch_colors[ch]), 0);

    g_app.selected_channel = ch;
}

void ui_log_append(const char *text)
{
    lv_textarea_add_text(g_ui.ta_log, text);
    lv_textarea_add_text(g_ui.ta_log, "\n");
    /* ????????????????????? */
    const char *current = lv_textarea_get_text(g_ui.ta_log);
    if (strlen(current) > 2000) {
        /* ????????1000??? */
        const char *tail = current + strlen(current) - 1000;
        lv_textarea_set_text(g_ui.ta_log, tail);
    }
}

void ui_set_scan_status(const char *text)
{
    lv_label_set_text(g_ui.lbl_scan_progress, text);
}

/*====================
 *  DATA PROCESSING
 *====================*/
void ui_process_rx_data(const uint8_t *data, uint16_t len)
{
    /* ??????????????????????? */
    for (uint16_t i = 0; i < len; i++) {
        if (g_app.raw_len < sizeof(g_app.raw_buf)) {
            g_app.raw_buf[g_app.raw_len++] = data[i];
        }
    }

    /* ?????: 0xAA + 800??????? + 0xBB */
    while (g_app.raw_len >= 802) {
        /* ????? 0xAA */
        uint16_t head_idx = 0;
        uint8_t found = 0;
        for (uint16_t i = 0; i < g_app.raw_len; i++) {
            if (g_app.raw_buf[i] == 0xAA) {
                head_idx = i;
                found = 1;
                break;
            }
        }

        if (!found) {
            g_app.raw_len = 0;
            break;
        }

        /* ?????????????? */
        if (head_idx > 0) {
            memmove(g_app.raw_buf, g_app.raw_buf + head_idx, g_app.raw_len - head_idx);
            g_app.raw_len -= head_idx;
        }

        if (g_app.raw_len < 802) break;

        /* ????�� 0xBB */
        if (g_app.raw_buf[801] == 0xBB) {
            /* ??��?: ???800?????????? */
            ui_append_wave_data(&g_app.raw_buf[1], 800);
            /* ??????????? */
            memmove(g_app.raw_buf, g_app.raw_buf + 802, g_app.raw_len - 802);
            g_app.raw_len -= 802;
        } else {
            /* ?��???????????? 0xAA */
            memmove(g_app.raw_buf, g_app.raw_buf + 1, g_app.raw_len - 1);
            g_app.raw_len -= 1;
        }
    }
}

void ui_process_result_data(const uint8_t *data, uint16_t len)
{
    /* ???????: "ch:value" ?? ?????? */
    char buf[64];
    uint16_t copy_len = (len < 63) ? len : 63;
    memcpy(buf, data, copy_len);
    buf[copy_len] = '\0';

    uint8_t ch = g_app.selected_channel;
    float raw_value = 0.0f;

    /* ??????? "ch:value" */
    char *colon = strchr(buf, ':');
    if (colon) {
        *colon = '\0';
        int ch_num = 0;
        if (sscanf(buf, "%d", &ch_num) == 1) {
            ch = (uint8_t)(ch_num - 1);
        }
        sscanf(colon + 1, "%f", &raw_value);
    } else {
        sscanf(buf, "%f", &raw_value);
    }

    if (ch < UI_CHANNEL_COUNT) {
        /* ??????? */
        const char *speed_txt = lv_textarea_get_text(g_ui.ta_speed);
        float speed = 0.0f;
        if (sscanf(speed_txt, "%f", &speed) != 1 || speed <= 0.0f) {
            speed = UI_SOUND_SPEED_DEFAULT;
        }
        g_app.sound_speed = speed;

        /* ??????: raw / 150000000 * (speed/2) * 1000 */
        float converted = raw_value * (1.0f / 150000000.0f) * (speed / 2.0f) * 1000.0f;
        if (converted < 0.0f) converted = 0.0f;
        if (converted > 99.99f) converted = 99.99f;

        ui_update_thickness(ch, converted);

        /* ??? */
        char log_buf[48];
        lv_snprintf(log_buf, sizeof(log_buf), "CH%02d: %.2fmm", ch + 1, (double)converted);
        ui_log_append(log_buf);
    }
}

/*====================
 *  AUTO SCAN
 *====================*/
static void _scan_timer_cb(lv_timer_t *timer)
{
    (void)timer;

    /* 链路掉线则中止扫描 */
    if (air780e_get_state() != AIR_STATE_READY) {
        ui_set_scan_status("Link lost, scan aborted");
        ui_log_append("Scan aborted: link lost");
        if (g_app.scan_timer) {
            lv_timer_del(g_app.scan_timer);
            g_app.scan_timer = NULL;
        }
        g_app.scan_state = SCAN_IDLE;
        return;
    }

    switch (g_app.scan_state) {
    case SCAN_SWITCHING: {
        char status[40];
        lv_snprintf(status, sizeof(status), "Switching -> CH%02d", g_app.scan_channel + 1);
        ui_set_scan_status(status);
        ui_select_channel(g_app.scan_channel);

        air780e_switch_channel(g_app.scan_channel);

        g_app.scan_state = SCAN_MEASURING;
        lv_timer_set_period(g_app.scan_timer, AUTO_SCAN_WAVE_DELAY);
        break;
    }
    case SCAN_MEASURING: {
        char status[40];
        lv_snprintf(status, sizeof(status), "CH%02d Sampling...", g_app.scan_channel + 1);
        ui_set_scan_status(status);
        ui_clear_wave();

        air780e_send_cmd("wave");

        g_app.scan_state = SCAN_WAIT_RESULT;
        lv_timer_set_period(g_app.scan_timer, AUTO_SCAN_WAVE_RECV_WINDOW);
        break;
    }
    case SCAN_WAIT_RESULT: {
        char status[40];
        lv_snprintf(status, sizeof(status), "CH%02d Computing...", g_app.scan_channel + 1);
        ui_set_scan_status(status);

        air780e_send_cmd("result");

        g_app.scan_state = SCAN_FINDING;
        lv_timer_set_period(g_app.scan_timer, AUTO_SCAN_FIND_DELAY);
        break;
    }
    case SCAN_FINDING: {
        char status[40];
        lv_snprintf(status, sizeof(status), "CH%02d Reading...", g_app.scan_channel + 1);
        ui_set_scan_status(status);

        air780e_send_cmd("find");
        /* 厚度值由 FPGA 通过 MQTT 返回, 在 ui_process_result_data 中处理 */

        char log_buf[32];
        lv_snprintf(log_buf, sizeof(log_buf), "CH%02d scan done", g_app.scan_channel + 1);
        ui_log_append(log_buf);

        g_app.scan_state = SCAN_NEXT;
        lv_timer_set_period(g_app.scan_timer, AUTO_SCAN_NEXT_DELAY);
        break;
    }
    case SCAN_NEXT: {
        uint8_t next_ch = g_app.scan_channel + 1;
        if (next_ch < UI_CHANNEL_COUNT) {
            g_app.scan_channel = next_ch;
            g_app.scan_state = SCAN_SWITCHING;
            lv_timer_set_period(g_app.scan_timer, 200);
        } else {
            g_app.scan_state = SCAN_DONE;
            ui_set_scan_status("Scan Complete! (12-CH)");
            ui_select_channel(0);
            lv_timer_del(g_app.scan_timer);
            g_app.scan_timer = NULL;
            g_app.scan_state = SCAN_IDLE;
            ui_log_append("All 12 channels done!");
        }
        break;
    }
    default:
        break;
    }
}

void ui_start_auto_scan(void)
{
    if (!g_app.connected) {
        ui_log_append("Not online, scan ignored");
        return;
    }
    if (air780e_get_state() != AIR_STATE_READY) {
        ui_log_append("Link not ready, scan ignored");
        return;
    }
    if (g_app.scan_state != SCAN_IDLE) return;

    /* 重置 12 通道厚度为未测量 */
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        ui_update_thickness(i, -1.0f);
    }

    g_app.scan_channel = 0;
    g_app.scan_state = SCAN_SWITCHING;
    ui_set_scan_status("Scan starting...");
    ui_log_append("Auto scan started");

    g_app.scan_timer = lv_timer_create(_scan_timer_cb, 100, NULL);
}

void ui_stop_auto_scan(void)
{
    if (g_app.scan_timer) {
        lv_timer_del(g_app.scan_timer);
        g_app.scan_timer = NULL;
    }
    g_app.scan_state = SCAN_IDLE;
    ui_set_scan_status("Scan stopped");
    ui_log_append("Auto scan stopped");
}
/*====================
 *  DATA SAVE TO W25Q128
 *====================*/
uint8_t ui_save_data(void)
{
    char log_buf[48];

    if (!data_save_is_ready()) {
        ui_log_append("Save: Flash not ready!");
        return (uint8_t)DSAVE_ERR_NOT_INIT;
    }

    ui_log_append("Saving...");

    /* 填充记录 */
    static data_record_t record;
    memset(&record, 0, sizeof(record));

    record.hdr.magic       = DATA_SAVE_MAGIC;
    record.hdr.active_ch   = g_app.selected_channel;
    record.hdr.sound_speed = g_app.sound_speed;

    /* 从 DS3231 获取时间 */
    ds3231_time_t rtc_time;
    if (ds3231_get_time(&rtc_time) == 0) {
        record.hdr.year   = rtc_time.year;
        record.hdr.month  = rtc_time.month;
        record.hdr.day    = rtc_time.date;
        record.hdr.hour   = rtc_time.hour;
        record.hdr.minute = rtc_time.minute;
        record.hdr.second = rtc_time.second;
    }

    memcpy(record.thickness, g_app.thickness, sizeof(record.thickness));
    memcpy(record.wave, g_app.wave_data, DATA_WAVE_POINTS * sizeof(int16_t));

    dsave_err_t ret = data_save_store(&record);

    if (ret == DSAVE_OK) {
        lv_snprintf(log_buf, sizeof(log_buf), "Saved #%d OK", data_save_get_count());
        ui_log_append(log_buf);
    } else if (ret == DSAVE_ERR_FULL) {
        ui_log_append("Flash FULL! Clear in History.");
    } else {
        lv_snprintf(log_buf, sizeof(log_buf), "Save FAILED (err=%d)", ret);
        ui_log_append(log_buf);
    }

    return (uint8_t)ret;
}