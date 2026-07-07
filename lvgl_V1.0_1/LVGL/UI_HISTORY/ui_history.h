/**
 * @file ui_history.h
 * @brief ????????? - ????? Flash ??????????¦Ê???????
 */

#ifndef UI_HISTORY_H
#define UI_HISTORY_H

#ifdef __cplusplus
extern "C" {
#endif

#include "lvgl.h"
#include "ui.h"

#define HIST_WAVE_POINTS    800

typedef struct {
    lv_obj_t *scr;
    lv_obj_t *lbl_title;
    lv_obj_t *btn_back;
    lv_obj_t *btn_clear;
    lv_obj_t *btn_delete;   /* delete currently selected record */
    lv_obj_t *lbl_file_count;

    lv_obj_t *record_list;

    lv_obj_t *chart;
    lv_chart_series_t *chart_series;
    lv_obj_t *lbl_chart_title;

    lv_obj_t *result_panel;
    lv_obj_t *result_labels[UI_CHANNEL_COUNT];
    lv_obj_t *lbl_info_timestamp;
    lv_obj_t *lbl_info_channel;
    lv_obj_t *lbl_info_speed;
} hist_ui_t;

extern hist_ui_t g_hist_ui;

void ui_history_create(void);
void ui_history_show(void);
void ui_history_back(void);
void ui_history_refresh_list(void);

#ifdef __cplusplus
}
#endif

#endif /* UI_HISTORY_H */