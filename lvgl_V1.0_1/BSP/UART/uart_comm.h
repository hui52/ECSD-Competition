/**
 * @file uart_comm.h
 * @brief 串口通信模块 - 用于与 FPGA 通信
 *        替代 Python 版本中的 MQTT 通信
 *        使用 STM32H743 的 UART7 作为数据通道
 */

#ifndef UART_COMM_H
#define UART_COMM_H

#ifdef __cplusplus
extern "C" {
#endif

#include "main.h"
#include <stdint.h>

/*====================
 *      DEFINES
 *====================*/
#define UART_RX_BUF_SIZE    2048
#define UART_COMM_UART      huart7   /* 使用 UART7 与 FPGA 通信 */

/* 接收数据类型判断 */
#define RX_TYPE_UNKNOWN     0
#define RX_TYPE_WAVE_DATA   1    /* 波形数据 (二进制) */
#define RX_TYPE_RESULT_DATA 2    /* 厚度结果 (文本) */

/*====================
 *      TYPEDEFS
 *====================*/
typedef struct {
    uint8_t  rx_buf[UART_RX_BUF_SIZE];
    uint16_t rx_len;
    volatile uint8_t rx_complete;

    /* DMA 接收缓冲 (双缓冲) */
    uint8_t  dma_buf[256];

    /* 当前接收的数据类型 */
    uint8_t  rx_type;
} uart_comm_t;

/*====================
 *  GLOBAL VARIABLES
 *====================*/
extern uart_comm_t g_uart_comm;
extern UART_HandleTypeDef huart7;

/*====================
 *  FUNCTION PROTOS
 *====================*/

/**
 * @brief 初始化串口通信
 *        开启 UART DMA 接收或 IT 接收
 */
void uart_comm_init(void);

/**
 * @brief 发送字符串到 FPGA
 * @param str 要发送的字符串
 */
//void uart_send_string(const char *str);

/**
 * @brief 发送原始数据到 FPGA
 * @param data 数据指针
 * @param len  数据长度
 */
void uart_send_data(const uint8_t *data, uint16_t len);

/**
 * @brief 在主循环中调用，处理接收到的数据
 *        此函数会调用 ui_process_rx_data 和 ui_process_result_data
 */
void uart_comm_poll(void);

/**
 * @brief UART 接收空闲中断回调 (在 stm32h7xx_it.c 中调用)
 * @param huart UART 句柄
 * @param size  收到的数据长度
 */
void uart_comm_rx_idle_callback(UART_HandleTypeDef *huart, uint16_t size);

#ifdef __cplusplus
}
#endif

#endif /* UART_COMM_H */
