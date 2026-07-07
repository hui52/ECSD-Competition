/**
 * @file ds3231.h
 * @brief DS3231 高精度 RTC 驱动
 *        I2C 地址: 0xD0(写) / 0xD1(读)
 *        与 GT911 (0x28/0x29) 共享 I2C1 (PB6-SCL, PB7-SDA)
 */

#ifndef DS3231_H
#define DS3231_H

#ifdef __cplusplus
extern "C" {
#endif

#include <stdint.h>

/*====================
 *      DEFINES
 *====================*/
#define DS3231_ADDR             0xD0    /* 7-bit addr 0x68, left-shifted */

/* 寄存器地址 */
#define DS3231_REG_SECONDS      0x00
#define DS3231_REG_MINUTES      0x01
#define DS3231_REG_HOURS        0x02
#define DS3231_REG_DAY          0x03    /* 星期 1~7 */
#define DS3231_REG_DATE         0x04    /* 日 1~31 */
#define DS3231_REG_MONTH        0x05
#define DS3231_REG_YEAR         0x06    /* 0~99 */
#define DS3231_REG_CONTROL      0x0E
#define DS3231_REG_STATUS       0x0F
#define DS3231_REG_TEMP_MSB     0x11
#define DS3231_REG_TEMP_LSB     0x12

/*====================
 *      TYPEDEFS
 *====================*/
typedef struct {
    uint8_t  second;    /* 0~59 */
    uint8_t  minute;    /* 0~59 */
    uint8_t  hour;      /* 0~23 */
    uint8_t  day;       /* 1~7 (星期) */
    uint8_t  date;      /* 1~31 */
    uint8_t  month;     /* 1~12 */
    uint8_t  year;      /* 0~99 (加 2000 得完整年份) */
} ds3231_time_t;

/*====================
 *  FUNCTION PROTOS
 *====================*/

/**
 * @brief  初始化 DS3231 (检测通信, 清除 OSF 标志)
 * @retval 0=成功, 1=失败
 */
uint8_t ds3231_init(void);

/**
 * @brief  读取当前时间
 * @param  t  输出时间结构体
 * @retval 0=成功, 1=失败
 */
uint8_t ds3231_get_time(ds3231_time_t *t);

/**
 * @brief  设置时间
 * @param  t  要设置的时间
 * @retval 0=成功, 1=失败
 */
uint8_t ds3231_set_time(const ds3231_time_t *t);

/**
 * @brief  读取芯片温度 (DS3231 内置温度传感器)
 * @return 温度值 (°C), 精度 0.25°C
 */
float ds3231_get_temperature(void);

#ifdef __cplusplus
}
#endif

#endif /* DS3231_H */
