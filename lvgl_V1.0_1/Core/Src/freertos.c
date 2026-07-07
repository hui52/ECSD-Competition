/* USER CODE BEGIN Header */
/**
  ******************************************************************************
  * File Name : freertos.c
  *
  *  STM32 UART5 <-> Air780E UART2 业务版
  *
  *  接收数据分发:
  *    AIR_DATA_WAVE   -> ui_process_rx_data() 或 ui_append_wave_data()
  *    AIR_DATA_RESULT -> ui_process_result_data()
  *    AIR_STATE_READY 变化 -> ui_set_connection_status()
  *
  *  注: UI 接口需要 LVGL mutex 保护, 但这些函数从任务调用 (经 air780e_poll),
  *      所以 commTask 持有 lvgl_MutexHandle 期间调用 air780e_poll().
  ******************************************************************************
  */
/* USER CODE END Header */

#include "FreeRTOS.h"
#include "task.h"
#include "main.h"
#include "cmsis_os.h"

#include "lvgl.h"
#include "lv_port_disp_template.h"
#include "lv_port_indev_template.h"
#include "ui.h"
#include "ui_history.h"
#include "data_save.h"
#include "ds3231.h"
#include "air780epm.h"
#include <stdio.h>
#include <string.h>

osThreadId_t displayTaskHandle;
const osThreadAttr_t displayTask_attributes = {
  .name = "displayTask",
  .stack_size = 8 * 1024,
  .priority = (osPriority_t) osPriorityNormal,
};

osMutexId_t lvgl_MutexHandle;
const osMutexAttr_t lvgl_Mutex_attributes = { .name = "lvgl_Mutex" };

osThreadId_t commTaskHandle;
const osThreadAttr_t commTask_attributes = {
  .name = "commTask",
  .stack_size = 4 * 1024,
  .priority = (osPriority_t) osPriorityAboveNormal,
};

osThreadId_t defaultTaskHandle;
const osThreadAttr_t defaultTask_attributes = {
  .name = "defaultTask",
  .stack_size = 128 * 4,
  .priority = (osPriority_t) osPriorityNormal,
};

void displayTask(void *argument);
void commTask(void *argument);
void StartDefaultTask(void *argument);
void MX_FREERTOS_Init(void);
void vApplicationTickHook(void);

void vApplicationTickHook(void) { lv_tick_inc(1); }

void MX_FREERTOS_Init(void) {
  lvgl_MutexHandle  = osMutexNew(&lvgl_Mutex_attributes);
  defaultTaskHandle = osThreadNew(StartDefaultTask, NULL, &defaultTask_attributes);
  displayTaskHandle = osThreadNew(displayTask, NULL, &displayTask_attributes);
  commTaskHandle    = osThreadNew(commTask,    NULL, &commTask_attributes);
}

void StartDefaultTask(void *argument)
{
  (void)argument;
  for(;;) { osDelay(100); }
}

void displayTask(void *argument)
{
    (void)argument;

    lv_init();
    lv_port_disp_init();
    lv_port_indev_init();

    HAL_Delay(50);
    if (ds3231_init() == 0) {
        /* ============================================================
         *  RTC time initialization
         *
         *  FORCE_SET_TIME = 1 : always write init_time on boot (use this
         *                       ONCE to set the correct current time)
         *  FORCE_SET_TIME = 0 : only write when RTC is invalid / blank
         *                       (normal operation, keeps battery-backed time)
         *
         *  Set FORCE_SET_TIME to 1, build, flash once, wait until you see
         *  the correct time on screen, then set it back to 0 and re-flash.
         * ============================================================ */
        #define FORCE_SET_TIME  0

        ds3231_time_t init_time = {
            .year = 26, .month = 7, .date = 1, .day = 3,
            .hour = 20, .minute = 59, .second = 0
        };

        if (FORCE_SET_TIME) {
            /* One-shot: set FORCE_SET_TIME = 1, flash once, then set back to 0. */
            ds3231_set_time(&init_time);
        } else {
            /* Normal boot: only write if the RTC content is clearly invalid
             * (blank chip / lost battery). Otherwise keep the battery-backed
             * time so the clock survives power loss.
             */
            ds3231_time_t now;
            if (ds3231_get_time(&now) != 0) {
                ds3231_set_time(&init_time);
            } else {
                uint8_t bad = 0;
                if (now.year > 99)                      bad = 1;
                if (now.month  < 1 || now.month  > 12)  bad = 1;
                if (now.date   < 1 || now.date   > 31)  bad = 1;
                if (now.hour   > 23)                    bad = 1;
                if (now.minute > 59)                    bad = 1;
                if (now.second > 59)                    bad = 1;
                /* fully-zero record (uninitialized chip) also treated as bad */
                if (now.year == 0 && now.month == 0 && now.date == 0 &&
                    now.hour == 0 && now.minute == 0 && now.second == 0) bad = 1;

                if (bad) {
                    ds3231_set_time(&init_time);
                }
            }
        }
    }

    data_save_init();
    ui_init();

    for(;;) {
        osMutexAcquire(lvgl_MutexHandle, portMAX_DELAY);
        lv_timer_handler();
        osMutexRelease(lvgl_MutexHandle);
        osDelay(5);
    }
}

/*====================
 *  AIR780E -> UI 数据分发回调
 *
 *  调用时机: 在 air780e_poll() 内部, 当解析出完整帧时
 *  调用上下文: commTask 任务, 且已持有 lvgl_MutexHandle (见下面 commTask)
 *====================*/
static volatile uint32_t s_rx_wave_count   = 0;
static volatile uint32_t s_rx_result_count = 0;

static void _air780e_data_callback(air_data_type_t type,
                                   const uint8_t *data, uint16_t len)
{
    switch (type) {
    case AIR_DATA_WAVE:
        s_rx_wave_count++;
        /* +DATA 帧的二进制部分.
         * Air780E Lua 端发的 +DATA,<len>,<binary> 中的 binary 格式有两种可能:
         *
         *   情况 A: binary = 800 字节裸数据 (无帧头)
         *           -> 直接 ui_append_wave_data
         *
         *   情况 B: binary = 0xAA + 800 字节 + 0xBB (共 802 字节)
         *           -> ui_process_rx_data 会做帧头帧尾校验
         *
         * 这里两种都兼容: 看长度自动判断
         */
        if (len == 802 && data[0] == 0xAA && data[801] == 0xBB) {
            /* 带帧头帧尾, 走完整解析 */
            ui_process_rx_data(data, len);
        } else if (len == 800) {
            /* 裸 800 字节, 直接送 chart */
            ui_append_wave_data(data, len);
        } else {
            /* 其它长度, 也尝试塞进去 (按 raw_buf 流式处理) */
            ui_process_rx_data(data, len);
        }
        break;

    case AIR_DATA_RESULT:
        s_rx_result_count++;
        ui_process_result_data(data, len);
        break;

    default:
        break;
    }
}

/*====================
 *  Comm task
 *====================*/
void commTask(void *argument)
{
    (void)argument;

    extern volatile uint32_t g_air_rx_total;
    extern volatile uint32_t g_air_idle_count;
    extern volatile uint32_t g_air_frame_count;

    osDelay(800);

    /* 启动连接状态显示 = Connecting */
    osMutexAcquire(lvgl_MutexHandle, portMAX_DELAY);
    ui_set_connection_status(2);
    ui_log_append("Waiting Air780E ready...");
    osMutexRelease(lvgl_MutexHandle);

    /* 初始化 Air780E 接收链路 */
    air780e_init(_air780e_data_callback);
    osDelay(500);

    /* 状态变化跟踪 */
    air_state_t last_state = AIR_STATE_OFFLINE;

    uint32_t tick_3s = 0;

    for (;;)
    {
        /* === 持有 LVGL mutex 期间调用 air780e_poll
         *    这样回调里的 ui_* 函数都是线程安全的 === */
        osMutexAcquire(lvgl_MutexHandle, portMAX_DELAY);

        air780e_poll();

        /* 监听 Air780E 链路状态变化, 更新 UI */
        air_state_t cur_state = air780e_get_state();
        if (cur_state != last_state) {
            if (cur_state == AIR_STATE_READY) {
                ui_set_connection_status(1);   /* Online */
                ui_log_append("Air780E READY (4G/MQTT up)");
            } else {
                ui_set_connection_status(2);   /* Connecting / Lost */
                ui_log_append("Air780E link LOST");
            }
            last_state = cur_state;
        }

        osMutexRelease(lvgl_MutexHandle);

        /* 每 3 秒打印一次接收统计 (调试用, 稳定后可关闭) */
        tick_3s++;
        if (tick_3s >= 600) {     /* 5ms * 600 = 3s */
            tick_3s = 0;

            char dbg[80];
            snprintf(dbg, sizeof(dbg),
                     "RX=%lu FR=%lu W=%lu R=%lu",
                     (unsigned long)g_air_rx_total,
                     (unsigned long)g_air_frame_count,
                     (unsigned long)s_rx_wave_count,
                     (unsigned long)s_rx_result_count);

            osMutexAcquire(lvgl_MutexHandle, portMAX_DELAY);
            ui_log_append(dbg);
            osMutexRelease(lvgl_MutexHandle);
        }

        osDelay(5);
    }
}