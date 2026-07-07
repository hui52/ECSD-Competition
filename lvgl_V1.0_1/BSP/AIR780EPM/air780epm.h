/**
 * @file air780epm.h
 * @brief AIR780E 4G MQTT 通信 (终端 STM32 侧) - LuatOS 透传协议
 *
 * 通信链路：
 *   STM32 ── UART5(115200) ── AIR780EPM(UART2) ── 4G/MQTT ── EMQX ── 边缘端 AIR780E ── UART1 ── FPGA板
 *
 * 上行协议 (AIR780E → STM32):
 *   +DATA,<len>,<binary...>\r\n      波形帧, binary = 0xAA + 800B + 0xBB
 *   +RESULT:<text>\r\n               结果, text = "<ch>:<value>"
 *   +STATUS:READY\r\n                MQTT 已连接
 *   +STATUS:LOST\r\n                 MQTT 已断开
 *
 * 下行协议 (STM32 → AIR780E):
 *   纯文本指令 + "\r\n"
 *     wave / result / stop / find
 *     ch1..ch12
 *     freq:<word>     (DDS 频率字, word = MHz * 2^32 / 125)
 *     cycle:<n>       (DDS 周期数, 1~10)
 *     scan_start / scan_stop
 */

#ifndef AIR780EPM_H
#define AIR780EPM_H

#ifdef __cplusplus
extern "C" {
#endif

#include <stdint.h>

/* DMA 接收缓冲 (单次 DMA 容量) - 必须 ≥ 一帧波形 802B + 头部 (~16B) + 余量 */
#define AIR_DMA_BUF_SIZE        1200

/* 数据类型 */
typedef enum {
    AIR_DATA_NONE = 0,
    AIR_DATA_WAVE,         /* 波形帧 (802 字节, 含 0xAA / 0xBB) */
    AIR_DATA_RESULT,       /* 结果文本 "ch:value" */
} air_data_type_t;

/* 链路状态 */
typedef enum {
    AIR_STATE_OFFLINE = 0,
    AIR_STATE_READY,
} air_state_t;

/* 数据回调: type=帧类型, data=载荷, len=长度 */
typedef void (*air_data_cb_t)(air_data_type_t type, const uint8_t *data, uint16_t len);

/* 初始化 (启动 DMA + 注册 IDLE 中断) */
void air780e_init(air_data_cb_t callback);

/* UART5 IDLE 中断处理函数, 在 UART5_IRQHandler 内调用 */
void air780e_uart_idle_handler(void);

/* 向 AIR780E 发送一条文本指令 (会自动追加 \r\n) */
void air780e_send_cmd(const char *cmd);

/* 切换通道 (会先发 stop, 延时 80ms, 再发 ch<n+1>) */
void air780e_switch_channel(uint8_t ch);

/* 获取当前链路状态 */
air_state_t air780e_get_state(void);

/* 主循环调用: 消费 DMA 缓冲, 解析完整帧并触发回调 */
void air780e_poll(void);

#ifdef __cplusplus
}
#endif

#endif

