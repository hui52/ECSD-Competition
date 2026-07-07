///**
// * @file uart_comm.c
// * @brief 串口通信模块实现
// *        通过 UART7 与 FPGA 通信，替代 Python 版本的 MQTT
// *
// *        数据通道说明:
// *        - UART7 TX -> FPGA: 发送控制命令 (stop, ch1~ch12, wave, result, find)
// *        - UART7 RX <- FPGA: 接收波形数据和厚度结果
// *
// *        接收数据协议:
// *        - 波形数据帧: 0xAA + 800字节 + 0xBB (二进制, 在 data 主题)
// *        - 厚度结果:   "ch:value" 文本格式 (在 result 主题)
// *
// *        在 STM32 上，通过串口 IDLE 中断 + DMA 来高效接收
// */

//#include "uart_comm.h"
//#include "ui.h"
//#include "usart.h"
//#include <string.h>
//#include <stdio.h>

///*====================
// *  GLOBAL VARIABLES
// *====================*/
//uart_comm_t g_uart_comm;

///* 区分波形数据和结果数据的辅助缓冲 */
//static uint8_t s_pending_buf[UART_RX_BUF_SIZE];
//static uint16_t s_pending_len = 0;
//static uint8_t  s_pending_type = RX_TYPE_UNKNOWN;
//static volatile uint8_t s_data_ready = 0;

///*====================
// *  INIT
// *====================*/
//void uart_comm_init(void)
//{
//    memset(&g_uart_comm, 0, sizeof(g_uart_comm));

//    /* 开启 UART IDLE 中断 + DMA 接收 */
//    __HAL_UART_ENABLE_IT(&UART_COMM_UART, UART_IT_IDLE);
//    HAL_UART_Receive_DMA(&UART_COMM_UART, g_uart_comm.dma_buf, sizeof(g_uart_comm.dma_buf));
//}

///*====================
// *  SEND
// *====================*/
//void uart_send_string(const char *str)
//{
//    if (str == NULL) return;
//    uint16_t len = (uint16_t)strlen(str);
//    HAL_UART_Transmit(&UART_COMM_UART, (uint8_t *)str, len, 100);
//}

//void uart_send_data(const uint8_t *data, uint16_t len)
//{
//    if (data == NULL || len == 0) return;
//    HAL_UART_Transmit(&UART_COMM_UART, (uint8_t *)data, len, 100);
//}

///*====================
// *  IDLE INTERRUPT CB
// *====================*/
///**
// * @brief 在 UART7 的 IDLE 中断中调用
// *        需要在 stm32h7xx_it.c 的 UART7_IRQHandler 中添加调用
// */
//void uart_comm_rx_idle_callback(UART_HandleTypeDef *huart, uint16_t size)
//{
//    if (huart->Instance != UART_COMM_UART.Instance) return;

//    /* 计算本次接收长度 */
//    uint16_t dma_remaining = __HAL_DMA_GET_COUNTER(huart->hdmarx);
//    uint16_t rx_len = sizeof(g_uart_comm.dma_buf) - dma_remaining;

//    if (rx_len > 0 && rx_len <= sizeof(g_uart_comm.dma_buf)) {
//        /* 判断数据类型:
//         * - 如果第一个字节是 0xAA，认为是波形二进制数据
//         * - 否则认为是文本结果数据
//         */
//        if (s_pending_len + rx_len <= UART_RX_BUF_SIZE) {
//            memcpy(s_pending_buf + s_pending_len, g_uart_comm.dma_buf, rx_len);
//            s_pending_len += rx_len;

//            /* 首字节判断类型 */
//            if (s_pending_type == RX_TYPE_UNKNOWN) {
//                if (s_pending_buf[0] == 0xAA) {
//                    s_pending_type = RX_TYPE_WAVE_DATA;
//                } else {
//                    s_pending_type = RX_TYPE_RESULT_DATA;
//                }
//            }
//            s_data_ready = 1;
//        }
//    }

//    /* 重新开启 DMA 接收 */
//    HAL_UART_Receive_DMA(&UART_COMM_UART, g_uart_comm.dma_buf, sizeof(g_uart_comm.dma_buf));
//}

///*====================
// *  POLL (主循环调用)
// *====================*/
//void uart_comm_poll(void)
//{
//    if (!s_data_ready) return;
//    s_data_ready = 0;

//    /* 临时复制数据，减少临界区 */
//    uint8_t  temp_buf[UART_RX_BUF_SIZE];
//    uint16_t temp_len;
//    uint8_t  temp_type;

//    __disable_irq();
//    memcpy(temp_buf, s_pending_buf, s_pending_len);
//    temp_len  = s_pending_len;
//    temp_type = s_pending_type;
//    s_pending_len  = 0;
//    s_pending_type = RX_TYPE_UNKNOWN;
//    __enable_irq();

//    if (temp_len == 0) return;

//    switch (temp_type) {
//    case RX_TYPE_WAVE_DATA:
//        /* 波形数据 -> 帧解析 */
//        ui_process_rx_data(temp_buf, temp_len);
//        break;

//    case RX_TYPE_RESULT_DATA:
//        /* 厚度结果 -> 文本解析 */
//        ui_process_result_data(temp_buf, temp_len);
//        break;

//    default:
//        break;
//    }
//}


