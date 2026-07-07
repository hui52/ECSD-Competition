/**
 * @file air780epm.c
 * @brief AIR780E 通信 - DMA buffer 固定到 SRAM4 绝对地址, 不需要改 scatter
 *
 *  STM32H743 SRAM4: 0x38000000, 大小 64KB, 在 D3 域, 不经过 D-Cache
 *  DMA1 可以访问 SRAM4
 *
 *  关键: 用指针 + 固定地址, 不声明数组, 完全不依赖 scatter 配置
 */

#include "air780epm.h"
#include "usart.h"
#include "main.h"
#include "cmsis_os.h"
#include <string.h>
#include <stdio.h>
#include <stdlib.h>

extern UART_HandleTypeDef huart5;

#define AIR_PARSE_BUF_SIZE      4096

/* ==========================================================
 *  DMA buffer 放在 SRAM4 绝对地址 0x38000000
 *  SRAM4 在 D3 域, 不经过 D-Cache, 没有缓存一致性问题
 * ==========================================================
 */
#define SRAM4_DMA_BUF_ADDR   0x38000000UL
#define s_dma_buf            ((uint8_t *)SRAM4_DMA_BUF_ADDR)

/*====================
 *  GLOBAL DEBUG
 *====================*/
volatile uint32_t g_air_rx_total    = 0;
volatile uint32_t g_air_idle_count  = 0;
volatile uint32_t g_air_frame_count = 0;
volatile uint8_t  g_air_last_rx[32];
volatile uint16_t g_air_last_rx_len = 0;

static air_state_t   s_state    = AIR_STATE_OFFLINE;
static air_data_cb_t s_callback = NULL;

static uint8_t  s_parse_buf[AIR_PARSE_BUF_SIZE];
static volatile uint16_t s_parse_len = 0;

/*====================
 *  HELPERS
 *====================*/
static void _append_parse_buf(const uint8_t *src, uint16_t n)
{
    if (n == 0) return;
    if (s_parse_len + n > AIR_PARSE_BUF_SIZE) {
        uint16_t drop = (s_parse_len + n) - AIR_PARSE_BUF_SIZE;
        if (drop >= s_parse_len) s_parse_len = 0;
        else { memmove(s_parse_buf, s_parse_buf + drop, s_parse_len - drop); s_parse_len -= drop; }
    }
    memcpy(s_parse_buf + s_parse_len, src, n);
    s_parse_len += n;
}

static void _consume_parse_buf(uint16_t n)
{
    if (n == 0) return;
    if (n >= s_parse_len) s_parse_len = 0;
    else { memmove(s_parse_buf, s_parse_buf + n, s_parse_len - n); s_parse_len -= n; }
}

static int _find_newline(uint16_t off)
{
    for (uint16_t i = off; i < s_parse_len; i++) {
        if (s_parse_buf[i] == '\n') return (int)(i - off);
    }
    return -1;
}

static uint16_t _try_one_frame(void)
{
    if (s_parse_len == 0) return 0;
    if (s_parse_buf[0] != '+') return 1;

    if (s_parse_len >= 6 && memcmp(s_parse_buf, "+DATA,", 6) == 0) {
        int comma2_rel = -1;
        for (uint16_t i = 6; i < s_parse_len; i++) {
            if (s_parse_buf[i] == ',') { comma2_rel = (int)i; break; }
            if (i - 6 > 8) return 1;
        }
        if (comma2_rel < 0) return 0;
        char num[10] = {0};
        uint16_t numlen = (uint16_t)(comma2_rel - 6);
        if (numlen == 0 || numlen >= sizeof(num)) return 1;
        memcpy(num, s_parse_buf + 6, numlen);
        int data_len = atoi(num);
        if (data_len <= 0 || data_len > AIR_PARSE_BUF_SIZE - (comma2_rel + 1) - 2) return 1;
        uint16_t frame_total = (uint16_t)comma2_rel + 1u + (uint16_t)data_len + 2u;
        if (s_parse_len < frame_total) return 0;
        const uint8_t *data_ptr = s_parse_buf + comma2_rel + 1;
        if (s_callback) s_callback(AIR_DATA_WAVE, data_ptr, (uint16_t)data_len);
        g_air_frame_count++;
        return frame_total;
    }

    if (s_parse_len >= 8 && memcmp(s_parse_buf, "+RESULT:", 8) == 0) {
        int nl = _find_newline(8);
        if (nl < 0) return 0;
        uint16_t line_end = (uint16_t)(8 + nl);
        uint16_t text_end = line_end;
        if (text_end > 8 && s_parse_buf[text_end - 1] == '\r') text_end--;
        if (text_end > 8 && s_callback) s_callback(AIR_DATA_RESULT, s_parse_buf + 8, text_end - 8);
        g_air_frame_count++;
        return (uint16_t)(line_end + 1);
    }

    if (s_parse_len >= 8 && memcmp(s_parse_buf, "+STATUS:", 8) == 0) {
        int nl = _find_newline(8);
        if (nl < 0) return 0;
        uint16_t line_end = (uint16_t)(8 + nl);
        uint16_t text_end = line_end;
        if (text_end > 8 && s_parse_buf[text_end - 1] == '\r') text_end--;
        if (text_end - 8 >= 5 && memcmp(s_parse_buf + 8, "READY", 5) == 0) s_state = AIR_STATE_READY;
        else if (text_end - 8 >= 4 && memcmp(s_parse_buf + 8, "LOST", 4) == 0) s_state = AIR_STATE_OFFLINE;
        g_air_frame_count++;
        return (uint16_t)(line_end + 1);
    }

    int nl = _find_newline(1);
    if (nl < 0) {
        if (s_parse_len > AIR_PARSE_BUF_SIZE / 2) return 1;
        return 0;
    }
    return (uint16_t)(1 + nl + 1);
}

static void _uart_send(const char *str)
{
    HAL_UART_Transmit(&huart5, (uint8_t *)str, strlen(str), 200);
}

/*====================
 *  PUBLIC API
 *====================*/

void air780e_init(air_data_cb_t callback)
{
    s_callback = callback;
    s_state    = AIR_STATE_OFFLINE;

    s_parse_len = 0;
    g_air_rx_total    = 0;
    g_air_idle_count  = 0;
    g_air_frame_count = 0;
    g_air_last_rx_len = 0;

    /* SRAM4 (D3 域) 默认就是使能的, 不需要单独开时钟 */

    /* 清零 SRAM4 buffer */
    memset(s_dma_buf, 0, AIR_DMA_BUF_SIZE);

    __HAL_UART_CLEAR_OREFLAG(&huart5);
    __HAL_UART_CLEAR_FEFLAG(&huart5);
    __HAL_UART_CLEAR_NEFLAG(&huart5);
    __HAL_UART_CLEAR_PEFLAG(&huart5);

    /* 启动 ST 官方推荐方式 */
    HAL_UARTEx_ReceiveToIdle_DMA(&huart5, s_dma_buf, AIR_DMA_BUF_SIZE);
    __HAL_DMA_DISABLE_IT(huart5.hdmarx, DMA_IT_HT);
}

void air780e_uart_idle_handler(void) { /* HAL 内部已处理 */ }

void HAL_UARTEx_RxEventCallback(UART_HandleTypeDef *huart, uint16_t Size)
{
    if (huart->Instance != UART5) return;

    g_air_idle_count++;

    if (Size > 0 && Size <= AIR_DMA_BUF_SIZE) {
        /* buffer 在 SRAM4 (D3 域), 不需要 Cache invalidate */
        _append_parse_buf(s_dma_buf, Size);
        g_air_rx_total += Size;

        uint16_t snap = (Size > 32) ? 32 : Size;
        for (uint16_t i = 0; i < snap; i++) {
            g_air_last_rx[i] = s_dma_buf[i];
        }
        g_air_last_rx_len = snap;
    }

    HAL_UARTEx_ReceiveToIdle_DMA(&huart5, s_dma_buf, AIR_DMA_BUF_SIZE);
    __HAL_DMA_DISABLE_IT(huart5.hdmarx, DMA_IT_HT);
}

void air780e_send_cmd(const char *cmd)
{
    if (!cmd) return;
    _uart_send(cmd);
    _uart_send("\r\n");
}

void air780e_switch_channel(uint8_t ch)
{
    if (ch >= 12) return;
    air780e_send_cmd("stop");
    osDelay(80);
    char buf[8];
    snprintf(buf, sizeof(buf), "ch%d", ch + 1);
    air780e_send_cmd(buf);
}

air_state_t air780e_get_state(void) { return s_state; }

void air780e_poll(void)
{
    while (s_parse_len > 0) {
        uint16_t consumed = _try_one_frame();
        if (consumed == 0) break;
        _consume_parse_buf(consumed);
    }
}