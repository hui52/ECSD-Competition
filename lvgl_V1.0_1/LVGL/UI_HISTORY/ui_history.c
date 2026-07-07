/**
 * @file ui_history.c
 * @brief ��ʷ��¼ҳ�� - ���ڲ� Flash ��ȡ, �ڴ�ӳ���㿽��
 */

#include "ui_history.h"
#include "data_save.h"
#include "w25qxx.h"
#include <stdio.h>
#include <string.h>

hist_ui_t g_hist_ui;

static int16_t s_selected_idx = -1;

static const uint32_t hist_ch_colors[12] = {
    0x00d4aa, 0x3fb950, 0xe3b341, 0xbc8cff,
    0xf85149, 0x58a6ff, 0x00b8d9, 0x57d9a3,
    0xffc400, 0x998dd9, 0xff7452, 0x4cc9f0
};

/* ˽����ʽ */
static lv_style_t s_style_topbar, s_style_panel;
static lv_style_t s_style_list_btn, s_style_list_btn_sel;
static lv_style_t s_style_btn_back, s_style_btn_del;
static uint8_t s_inited = 0;

/* ǰ������ */
static void _init_styles(void);
static void _build_topbar(lv_obj_t *parent);
static void _build_list(lv_obj_t *parent);
static void _build_wave(lv_obj_t *parent);
static void _build_result(lv_obj_t *parent);
static void _cb_back(lv_event_t *e);
static void _cb_clear(lv_event_t *e);
static void _cb_delete(lv_event_t *e);
static void _show_confirm_dialog(const char *msg, lv_event_cb_t on_confirm);
static void _do_clear_all(lv_event_t *e);
static void _do_delete_selected(lv_event_t *e);
static void _cb_item(lv_event_t *e);
static void _show_record(uint16_t idx);
static void _clear_display(void);

/* ==================== STYLES ==================== */
static void _init_styles(void)
{
    if (s_inited) return;
    s_inited = 1;

    lv_style_init(&s_style_topbar);
    lv_style_set_bg_color(&s_style_topbar, lv_color_hex(0x161b22));
    lv_style_set_bg_opa(&s_style_topbar, LV_OPA_COVER);
    lv_style_set_border_width(&s_style_topbar, 0);
    lv_style_set_radius(&s_style_topbar, 0);
    lv_style_set_pad_all(&s_style_topbar, 6);

    lv_style_init(&s_style_panel);
    lv_style_set_bg_color(&s_style_panel, lv_color_hex(0x1c2333));
    lv_style_set_bg_opa(&s_style_panel, LV_OPA_COVER);
    lv_style_set_border_color(&s_style_panel, lv_color_hex(0x30363d));
    lv_style_set_border_width(&s_style_panel, 1);
    lv_style_set_radius(&s_style_panel, 8);
    lv_style_set_pad_all(&s_style_panel, 8);

    lv_style_init(&s_style_list_btn);
    lv_style_set_bg_color(&s_style_list_btn, lv_color_hex(0x21262d));
    lv_style_set_bg_opa(&s_style_list_btn, LV_OPA_COVER);
    lv_style_set_text_color(&s_style_list_btn, lv_color_hex(0x8b949e));
    lv_style_set_border_width(&s_style_list_btn, 1);
    lv_style_set_border_color(&s_style_list_btn, lv_color_hex(0x30363d));
    lv_style_set_radius(&s_style_list_btn, 6);
    lv_style_set_pad_ver(&s_style_list_btn, 8);
    lv_style_set_pad_hor(&s_style_list_btn, 6);

    lv_style_init(&s_style_list_btn_sel);
    lv_style_set_bg_color(&s_style_list_btn_sel, lv_color_hex(0x1a3a2a));
    lv_style_set_border_color(&s_style_list_btn_sel, lv_color_hex(0x00d4aa));
    lv_style_set_border_width(&s_style_list_btn_sel, 2);
    lv_style_set_text_color(&s_style_list_btn_sel, lv_color_hex(0xe6edf3));

    lv_style_init(&s_style_btn_back);
    lv_style_set_bg_color(&s_style_btn_back, lv_color_hex(0x58a6ff));
    lv_style_set_bg_opa(&s_style_btn_back, LV_OPA_COVER);
    lv_style_set_text_color(&s_style_btn_back, lv_color_hex(0x0f1117));
    lv_style_set_radius(&s_style_btn_back, 6);
    lv_style_set_border_width(&s_style_btn_back, 0);

    lv_style_init(&s_style_btn_del);
    lv_style_set_bg_color(&s_style_btn_del, lv_color_hex(0xf85149));
    lv_style_set_bg_opa(&s_style_btn_del, LV_OPA_COVER);
    lv_style_set_text_color(&s_style_btn_del, lv_color_hex(0x0f1117));
    lv_style_set_radius(&s_style_btn_del, 6);
    lv_style_set_border_width(&s_style_btn_del, 0);
}

/* ==================== CREATE ==================== */
void ui_history_create(void)
{
    _init_styles();

    g_hist_ui.scr = lv_obj_create(NULL);
    lv_obj_set_style_bg_color(g_hist_ui.scr, lv_color_hex(0x0f1117), 0);
    lv_obj_set_style_bg_opa(g_hist_ui.scr, LV_OPA_COVER, 0);

    lv_obj_t *topbar = lv_obj_create(g_hist_ui.scr);
    lv_obj_add_style(topbar, &s_style_topbar, 0);
    lv_obj_set_size(topbar, 1024, 48);
    lv_obj_set_pos(topbar, 0, 0);
    lv_obj_clear_flag(topbar, LV_OBJ_FLAG_SCROLLABLE);
    _build_topbar(topbar);

    lv_obj_t *lp = lv_obj_create(g_hist_ui.scr);
    lv_obj_add_style(lp, &s_style_panel, 0);
    lv_obj_set_pos(lp, 4, 52);
    lv_obj_set_size(lp, 270, 544);
    lv_obj_set_style_pad_all(lp, 4, 0);
    _build_list(lp);

    lv_obj_t *wp = lv_obj_create(g_hist_ui.scr);
    lv_obj_add_style(wp, &s_style_panel, 0);
    lv_obj_set_pos(wp, 278, 52);
    lv_obj_set_size(wp, 468, 544);
    _build_wave(wp);

    lv_obj_t *rp = lv_obj_create(g_hist_ui.scr);
    lv_obj_add_style(rp, &s_style_panel, 0);
    lv_obj_set_pos(rp, 750, 52);
    lv_obj_set_size(rp, 270, 544);
    _build_result(rp);

    _clear_display();
}

/* ==================== TOP BAR ==================== */
static void _build_topbar(lv_obj_t *parent)
{
    g_hist_ui.btn_back = lv_btn_create(parent);
    lv_obj_add_style(g_hist_ui.btn_back, &s_style_btn_back, 0);
    lv_obj_set_size(g_hist_ui.btn_back, 90, 40);
    lv_obj_align(g_hist_ui.btn_back, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_add_event_cb(g_hist_ui.btn_back, _cb_back, LV_EVENT_CLICKED, NULL);
    lv_obj_t *l = lv_label_create(g_hist_ui.btn_back);
    lv_label_set_text(l,  "返回 ");
    lv_obj_set_style_text_font(l, &font_24, 0);
    lv_obj_center(l);

    g_hist_ui.lbl_title = lv_label_create(parent);
    lv_label_set_text(g_hist_ui.lbl_title,  "历史记录 ");
    lv_obj_set_style_text_color(g_hist_ui.lbl_title, lv_color_hex(0x00d4aa), 0);
    lv_obj_set_style_text_font(g_hist_ui.lbl_title, &font_24, 0);
    lv_obj_align(g_hist_ui.lbl_title, LV_ALIGN_CENTER, 0, 0);

    g_hist_ui.lbl_file_count = lv_label_create(parent);
    lv_label_set_text(g_hist_ui.lbl_file_count, "0/78");
    lv_obj_set_style_text_font(g_hist_ui.lbl_file_count, &font_24, 0);
    lv_obj_set_style_text_color(g_hist_ui.lbl_file_count, lv_color_hex(0x8b949e), 0);
    lv_obj_align(g_hist_ui.lbl_file_count, LV_ALIGN_RIGHT_MID, -220, 0);

    /* Delete-current button (rightmost) */
    g_hist_ui.btn_delete = lv_btn_create(parent);
    lv_obj_add_style(g_hist_ui.btn_delete, &s_style_btn_del, 0);
    lv_obj_set_size(g_hist_ui.btn_delete, 100, 32);
    lv_obj_align(g_hist_ui.btn_delete, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_add_event_cb(g_hist_ui.btn_delete, _cb_delete, LV_EVENT_CLICKED, NULL);
    l = lv_label_create(g_hist_ui.btn_delete);
    lv_label_set_text(l, " 删除 ");
    lv_obj_set_style_text_font(l, &font_24, 0);
    lv_obj_center(l);

    /* Clear-all button (moved to left of delete) */
    g_hist_ui.btn_clear = lv_btn_create(parent);
    lv_obj_add_style(g_hist_ui.btn_clear, &s_style_btn_del, 0);
    lv_obj_set_size(g_hist_ui.btn_clear, 100, 32);
    lv_obj_align(g_hist_ui.btn_clear, LV_ALIGN_RIGHT_MID, -108, 0);
    lv_obj_add_event_cb(g_hist_ui.btn_clear, _cb_clear, LV_EVENT_CLICKED, NULL);
    l = lv_label_create(g_hist_ui.btn_clear);
    lv_label_set_text(l,  " 清除 ");
    lv_obj_set_style_text_font(l, &font_24, 0);
    lv_obj_center(l);
}

/* ==================== LIST (ʹ�� lv_table ��� lv_list, ������) ==================== */
static void _build_list(lv_obj_t *parent)
{
    g_hist_ui.record_list = lv_table_create(parent);
    lv_obj_set_size(g_hist_ui.record_list, LV_PCT(100), LV_PCT(100));
    lv_table_set_col_cnt(g_hist_ui.record_list, 1);
    lv_table_set_col_width(g_hist_ui.record_list, 0, 248);

    /* ��ʽ */
    lv_obj_set_style_bg_opa(g_hist_ui.record_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(g_hist_ui.record_list, 0, 0);

    /* ��Ԫ����ʽ */
    lv_obj_set_style_bg_color(g_hist_ui.record_list, lv_color_hex(0x21262d), LV_PART_ITEMS);
    lv_obj_set_style_bg_opa(g_hist_ui.record_list, LV_OPA_COVER, LV_PART_ITEMS);
    lv_obj_set_style_text_color(g_hist_ui.record_list, lv_color_hex(0x8b949e), LV_PART_ITEMS);
    lv_obj_set_style_text_font(g_hist_ui.record_list, &lv_font_montserrat_12, LV_PART_ITEMS);
    lv_obj_set_style_border_color(g_hist_ui.record_list, lv_color_hex(0x30363d), LV_PART_ITEMS);
    lv_obj_set_style_border_width(g_hist_ui.record_list, 1, LV_PART_ITEMS);
    lv_obj_set_style_pad_ver(g_hist_ui.record_list, 6, LV_PART_ITEMS);
    lv_obj_set_style_pad_hor(g_hist_ui.record_list, 6, LV_PART_ITEMS);

    lv_obj_add_event_cb(g_hist_ui.record_list, _cb_item, LV_EVENT_VALUE_CHANGED, NULL);
}

/* ==================== WAVE ==================== */
static void _build_wave(lv_obj_t *parent)
{
    g_hist_ui.lbl_chart_title = lv_label_create(parent);
    lv_label_set_text(g_hist_ui.lbl_chart_title, "波形 ");
    lv_obj_set_style_text_font(g_hist_ui.lbl_chart_title, &font_24, 0);
    lv_obj_set_style_text_color(g_hist_ui.lbl_chart_title, lv_color_hex(0x00d4aa), 0);
    lv_obj_align(g_hist_ui.lbl_chart_title, LV_ALIGN_TOP_MID, 0, 0);

    g_hist_ui.chart = lv_chart_create(parent);
    lv_obj_set_size(g_hist_ui.chart, 440, 480);
    lv_obj_align(g_hist_ui.chart, LV_ALIGN_BOTTOM_MID, 0, -4);
    lv_chart_set_type(g_hist_ui.chart, LV_CHART_TYPE_LINE);
    lv_chart_set_point_count(g_hist_ui.chart, HIST_WAVE_POINTS);
    lv_chart_set_range(g_hist_ui.chart, LV_CHART_AXIS_PRIMARY_Y, 0, 260);
    lv_chart_set_div_line_count(g_hist_ui.chart, 5, 8);
    lv_chart_set_update_mode(g_hist_ui.chart, LV_CHART_UPDATE_MODE_SHIFT);

    lv_obj_set_style_bg_color(g_hist_ui.chart, lv_color_hex(0x0f1117), 0);
    lv_obj_set_style_bg_opa(g_hist_ui.chart, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(g_hist_ui.chart, lv_color_hex(0x30363d), 0);
    lv_obj_set_style_line_color(g_hist_ui.chart, lv_color_hex(0x30363d), LV_PART_MAIN);
    lv_obj_set_style_line_opa(g_hist_ui.chart, LV_OPA_30, LV_PART_MAIN);

    g_hist_ui.chart_series = lv_chart_add_series(g_hist_ui.chart,
        lv_color_hex(0xe3b341), LV_CHART_AXIS_PRIMARY_Y);
    lv_obj_set_style_size(g_hist_ui.chart, 0, LV_PART_INDICATOR);

    for (int i = 0; i < HIST_WAVE_POINTS; i++)
        lv_chart_set_next_value(g_hist_ui.chart, g_hist_ui.chart_series, 0);
}

/* ==================== RESULT ==================== */
static void _build_result(lv_obj_t *parent)
{
    lv_obj_t *info = lv_obj_create(parent);
    lv_obj_set_size(info, LV_PCT(100), 80);
    lv_obj_set_style_bg_color(info, lv_color_hex(0x21262d), 0);
    lv_obj_set_style_bg_opa(info, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(info, lv_color_hex(0x30363d), 0);
    lv_obj_set_style_border_width(info, 1, 0);
    lv_obj_set_style_radius(info, 6, 0);
    lv_obj_set_style_pad_all(info, 6, 0);
    lv_obj_clear_flag(info, LV_OBJ_FLAG_SCROLLABLE);

    g_hist_ui.lbl_info_timestamp = lv_label_create(info);
    lv_label_set_text(g_hist_ui.lbl_info_timestamp, "Time: --");
    lv_obj_set_style_text_color(g_hist_ui.lbl_info_timestamp, lv_color_hex(0x8b949e), 0);
    lv_obj_align(g_hist_ui.lbl_info_timestamp, LV_ALIGN_TOP_LEFT, 0, 0);

    g_hist_ui.lbl_info_channel = lv_label_create(info);
    lv_label_set_text(g_hist_ui.lbl_info_channel, "Channel: --");
    lv_obj_set_style_text_color(g_hist_ui.lbl_info_channel, lv_color_hex(0x8b949e), 0);
    lv_obj_align(g_hist_ui.lbl_info_channel, LV_ALIGN_TOP_LEFT, 0, 20);

    g_hist_ui.lbl_info_speed = lv_label_create(info);
    lv_label_set_text(g_hist_ui.lbl_info_speed, "Speed: -- m/s");
    lv_obj_set_style_text_color(g_hist_ui.lbl_info_speed, lv_color_hex(0x8b949e), 0);
    lv_obj_align(g_hist_ui.lbl_info_speed, LV_ALIGN_TOP_LEFT, 0, 40);

    lv_obj_t *t = lv_label_create(parent);
    lv_label_set_text(t, "Results");
    lv_obj_set_style_text_color(t, lv_color_hex(0x00d4aa), 0);
    lv_obj_align_to(t, info, LV_ALIGN_OUT_BOTTOM_LEFT, 0, 8);

    lv_obj_t *grid = lv_obj_create(parent);
    lv_obj_set_size(grid, LV_PCT(100), LV_SIZE_CONTENT);
    lv_obj_set_style_bg_opa(grid, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(grid, 0, 0);
    lv_obj_set_style_pad_all(grid, 0, 0);
    lv_obj_set_flex_flow(grid, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_style_pad_row(grid, 4, 0);
    lv_obj_set_style_pad_column(grid, 4, 0);
    lv_obj_align_to(grid, t, LV_ALIGN_OUT_BOTTOM_LEFT, 0, 6);

    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        lv_obj_t *card = lv_obj_create(grid);
        lv_obj_set_size(card, 120, 32);
        lv_obj_set_style_bg_color(card, lv_color_hex(0x21262d), 0);
        lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
        lv_obj_set_style_border_color(card, lv_color_hex(hist_ch_colors[i]), 0);
        lv_obj_set_style_border_width(card, 1, 0);
        lv_obj_set_style_radius(card, 4, 0);
        lv_obj_set_style_pad_all(card, 3, 0);
        lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

        g_hist_ui.result_labels[i] = lv_label_create(card);
        char buf[20];
        lv_snprintf(buf, sizeof(buf), "CH%02d: --", i + 1);
        lv_label_set_text(g_hist_ui.result_labels[i], buf);
        lv_obj_set_style_text_color(g_hist_ui.result_labels[i],
            lv_color_hex(hist_ch_colors[i]), 0);
        lv_obj_set_style_text_font(g_hist_ui.result_labels[i], &lv_font_montserrat_12, 0);
        lv_obj_center(g_hist_ui.result_labels[i]);
    }
}

/* ==================== CALLBACKS ==================== */
static void _cb_back(lv_event_t *e) { (void)e; ui_history_back(); }

static void _cb_clear(lv_event_t *e)
{
    (void)e;
    _show_confirm_dialog("清除全部记录?", _do_clear_all);
}

static void _do_clear_all(lv_event_t *e)
{
    (void)e;
    data_save_clear_all();
    _clear_display();
    s_selected_idx = -1;
    ui_history_refresh_list();
}

static void _cb_delete(lv_event_t *e)
{
    (void)e;
    if (s_selected_idx < 0) {
        /* nothing selected, just ignore */
        return;
    }
    _show_confirm_dialog("删除此记录?", _do_delete_selected);
}

static void _do_delete_selected(lv_event_t *e)
{
    (void)e;
    if (s_selected_idx < 0) return;

    uint16_t idx = (uint16_t)s_selected_idx;
    dsave_err_t err = data_save_delete(idx);
    if (err != DSAVE_OK) {
        /* silently ignore, or you could show an error dialog here */
        return;
    }
    _clear_display();
    s_selected_idx = -1;
    ui_history_refresh_list();
}

/* ------------------------------------------------------------------
 * Generic confirm dialog (modal, blocking, using LVGL msgbox)
 *   msg        : text to show
 *   on_confirm : callback invoked when user taps "OK"
 *                (called with a synthesized CLICKED event)
 * ------------------------------------------------------------------ */
static lv_event_cb_t s_pending_confirm_cb = NULL;

static void _confirm_dialog_event(lv_event_t *e)
{
    lv_obj_t *mbox = lv_event_get_current_target(e);
    const char *txt = lv_msgbox_get_active_btn_text(mbox);

    if (txt != NULL) {
        /* First button ("确定") -> invoke confirm callback */
        if (strcmp(txt, "确定") == 0) {
            if (s_pending_confirm_cb) {
                s_pending_confirm_cb(e);
            }
        }
    }
    s_pending_confirm_cb = NULL;
    lv_msgbox_close(mbox);
}

static void _show_confirm_dialog(const char *msg, lv_event_cb_t on_confirm)
{
    static const char *btns[] = { "确定", "取消", "" };
    s_pending_confirm_cb = on_confirm;

    lv_obj_t *mbox = lv_msgbox_create(NULL, "确认", msg, btns, false);
    /* style the modal a bit */
    lv_obj_set_style_bg_color(mbox, lv_color_hex(0x1c2333), 0);
    lv_obj_set_style_border_color(mbox, lv_color_hex(0x30363d), 0);
    lv_obj_set_style_text_color(mbox, lv_color_hex(0xe6edf3), 0);
    lv_obj_set_style_text_font(mbox, &font_24, 0);
    lv_obj_set_width(mbox, 360);
    lv_obj_center(mbox);
    lv_obj_add_event_cb(mbox, _confirm_dialog_event, LV_EVENT_VALUE_CHANGED, NULL);
}

static void _cb_item(lv_event_t *e)
{
    lv_obj_t *table = lv_event_get_target(e);
    uint16_t row, col;
    lv_table_get_selected_cell(table, &row, &col);

    if (row == LV_TABLE_CELL_NONE) return;

    uint16_t count = data_save_get_count();
    if (count == 0) return;

    /* �������ǵ����: row 0 = ���¼�¼ */
    uint16_t record_idx = (count - 1) - row;
    s_selected_idx = (int16_t)record_idx;
    _show_record(record_idx);
}

/* ==================== DISPLAY ==================== */
/* ��̬������, ����ջ�Ϸ��� 1664 �ֽ� */
static data_record_t s_loaded_record;

static void _show_record(uint16_t idx)
{
    /* �� W25Q128 ��ȡ�� RAM ������ */
    dsave_err_t ret = data_save_load(idx, &s_loaded_record);
    if (ret != DSAVE_OK) {
        lv_label_set_text(g_hist_ui.lbl_chart_title, "Read failed!");
        return;
    }

    const data_record_t *rec = &s_loaded_record;

    /* ���� */
    lv_chart_set_all_value(g_hist_ui.chart, g_hist_ui.chart_series, 0);
    for (uint16_t i = 0; i < DATA_WAVE_POINTS; i++) {
        lv_chart_set_next_value(g_hist_ui.chart, g_hist_ui.chart_series,
                                (lv_coord_t)rec->wave[i]);
    }
    lv_chart_refresh(g_hist_ui.chart);

    char buf[48];
    lv_snprintf(buf, sizeof(buf), "波形 - CH%02d (800 pts)", rec->hdr.active_ch + 1);
    lv_label_set_text(g_hist_ui.lbl_chart_title, buf);

    /* ʱ�� */
    lv_snprintf(buf, sizeof(buf), "Time: 20%02d/%02d/%02d %02d:%02d:%02d",
        rec->hdr.year, rec->hdr.month, rec->hdr.day,
        rec->hdr.hour, rec->hdr.minute, rec->hdr.second);
    lv_label_set_text(g_hist_ui.lbl_info_timestamp, buf);

    lv_snprintf(buf, sizeof(buf), "Channel: CH%02d", rec->hdr.active_ch + 1);
    lv_label_set_text(g_hist_ui.lbl_info_channel, buf);

    lv_snprintf(buf, sizeof(buf), "Speed: %d m/s", (int)(rec->hdr.sound_speed + 0.5f));
    lv_label_set_text(g_hist_ui.lbl_info_speed, buf);

    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        float v = rec->thickness[i];
        if (v < 0.0f) {
            /* No data for this channel */
            lv_snprintf(buf, sizeof(buf), "CH%02d: --.--", i + 1);
        } else {
            /* Split integer / fraction to avoid %f (lv_snprintf may not support float) */
            if (v > 99.99f) v = 99.99f;
            int int_part  = (int)v;
            int frac_part = (int)((v - (float)int_part) * 100.0f + 0.5f);
            if (frac_part >= 100) { int_part += 1; frac_part -= 100; }
            lv_snprintf(buf, sizeof(buf), "CH%02d: %d.%02dmm",
                        i + 1, int_part, frac_part);
        }
        lv_label_set_text(g_hist_ui.result_labels[i], buf);
    }
}

static void _clear_display(void)
{
    if (g_hist_ui.chart && g_hist_ui.chart_series) {
        lv_chart_set_all_value(g_hist_ui.chart, g_hist_ui.chart_series, 0);
        lv_chart_refresh(g_hist_ui.chart);
    }
    if (g_hist_ui.lbl_chart_title)
        lv_label_set_text(g_hist_ui.lbl_chart_title, "波形 ");
        lv_obj_set_style_text_font(g_hist_ui.lbl_chart_title, &font_24, 0);
    if (g_hist_ui.lbl_info_timestamp)
        lv_label_set_text(g_hist_ui.lbl_info_timestamp, "Time: --");
    if (g_hist_ui.lbl_info_channel)
        lv_label_set_text(g_hist_ui.lbl_info_channel, "Channel: --");
    if (g_hist_ui.lbl_info_speed)
        lv_label_set_text(g_hist_ui.lbl_info_speed, "Speed: -- m/s");
    for (int i = 0; i < UI_CHANNEL_COUNT; i++) {
        if (g_hist_ui.result_labels[i]) {
            char buf[20];
            lv_snprintf(buf, sizeof(buf), "CH%02d: --", i + 1);
            lv_label_set_text(g_hist_ui.result_labels[i], buf);
        }
    }
}

/* ==================== PUBLIC API ==================== */
void ui_history_show(void)
{
    if (!g_hist_ui.scr) ui_history_create();

    if (!data_save_is_ready()) {
        /* W25Q128 δ���� */
        lv_table_set_row_cnt(g_hist_ui.record_list, 1);
        lv_table_set_cell_value(g_hist_ui.record_list, 0, 0, "Flash not ready");
        lv_label_set_text(g_hist_ui.lbl_file_count, "ERR");
    } else {
        ui_history_refresh_list();
    }

    _clear_display();
    s_selected_idx = -1;

    lv_scr_load(g_hist_ui.scr);
}

void ui_history_back(void)
{
    lv_scr_load(g_ui.scr);
}

void ui_history_refresh_list(void)
{
    uint16_t count = data_save_get_count();
    uint16_t max   = data_save_get_max();

    char buf[24];
    lv_snprintf(buf, sizeof(buf), "%d/%d", count, max);
    lv_label_set_text(g_hist_ui.lbl_file_count, buf);

    if (count == 0) {
        lv_table_set_row_cnt(g_hist_ui.record_list, 1);
        lv_table_set_cell_value(g_hist_ui.record_list, 0, 0, "No saved records");
        return;
    }

    lv_table_set_row_cnt(g_hist_ui.record_list, count);

    /* ֻ��ȡÿ����¼��ͷ��������ʾ�б� (16 �ֽ�, ����) */
    data_header_t hdr;
    for (uint16_t row = 0; row < count; row++) {
        uint16_t rec_idx = (count - 1) - row;

        /* ֻ�� 16 �ֽ�ͷ��, �������� 1664 �ֽ� */
        w25q_err_t r = w25qxx_read(
            DSAVE_DATA_ADDR + (uint32_t)rec_idx * DSAVE_RECORD_SPACING,
            (uint8_t *)&hdr, sizeof(data_header_t));

        char label[36];
        if (r == W25Q_OK && hdr.magic == DATA_SAVE_MAGIC) {
            lv_snprintf(label, sizeof(label), "#%02d CH%02d 20%02d/%02d/%02d %02d:%02d",
                rec_idx + 1, hdr.active_ch + 1,
                hdr.year, hdr.month, hdr.day,
                hdr.hour, hdr.minute);
        } else {
            lv_snprintf(label, sizeof(label), "#%02d (invalid)", rec_idx + 1);
        }
        lv_table_set_cell_value(g_hist_ui.record_list, row, 0, label);
    }
}