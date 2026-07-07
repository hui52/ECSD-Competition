/**
 * @file ds3231.c
 * @brief DS3231 高精度 RTC 驱动实现
 *        共享 I2C1 总线 (与 GT911 触摸共存)
 *        DS3231: 0xD0, GT911: 0x28 — 地址不冲突
 */

#include "ds3231.h"
#include "i2c.h"
#include "main.h"

#define DS3231_I2C      hi2c1
#define DS3231_ADDR     0xD0    /* 统一使用写地址, HAL 内部处理 R/W 位 */
#define DS3231_TIMEOUT  200     /* ms, 留足余量 */

/*====================
 *  BCD 转换
 *====================*/
static inline uint8_t _bcd2dec(uint8_t bcd)
{
    return (bcd >> 4) * 10 + (bcd & 0x0F);
}

static inline uint8_t _dec2bcd(uint8_t dec)
{
    return ((dec / 10) << 4) | (dec % 10);
}

/*====================
 *  底层读写 (统一用 DS3231_ADDR = 0xD0)
 *====================*/
static uint8_t _read_regs(uint8_t reg, uint8_t *buf, uint8_t len)
{
    if (HAL_I2C_Mem_Read(&DS3231_I2C, DS3231_ADDR, reg,
                          I2C_MEMADD_SIZE_8BIT, buf, len, DS3231_TIMEOUT) != HAL_OK)
        return 1;
    return 0;
}

static uint8_t _write_regs(uint8_t reg, uint8_t *buf, uint8_t len)
{
    if (HAL_I2C_Mem_Write(&DS3231_I2C, DS3231_ADDR, reg,
                           I2C_MEMADD_SIZE_8BIT, buf, len, DS3231_TIMEOUT) != HAL_OK)
        return 1;
    return 0;
}

/*====================
 *  I2C 总线恢复
 *====================*/
static void _i2c_bus_recovery(void)
{
    /* 如果总线 BUSY, 尝试软件复位 I2C 外设 */
    if (__HAL_I2C_GET_FLAG(&DS3231_I2C, I2C_FLAG_BUSY)) {
        __HAL_I2C_DISABLE(&DS3231_I2C);
        HAL_Delay(1);
        __HAL_I2C_ENABLE(&DS3231_I2C);
        HAL_Delay(1);
    }
}

/*====================
 *  PUBLIC API
 *====================*/

uint8_t ds3231_init(void)
{
    /* GT911 初始化后 I2C 总线可能处于忙状态, 先恢复 */
    _i2c_bus_recovery();
    HAL_Delay(10);

    /* 检测 DS3231 是否在线 (多次重试) */
    uint8_t retry;
    for (retry = 0; retry < 5; retry++) {
        if (HAL_I2C_IsDeviceReady(&DS3231_I2C, DS3231_ADDR, 2, DS3231_TIMEOUT) == HAL_OK)
            break;
        HAL_Delay(10);
    }
    if (retry >= 5)
        return 1;

    /* 读取状态寄存器, 清除 OSF */
    uint8_t status = 0;
    if (_read_regs(DS3231_REG_STATUS, &status, 1) != 0)
        return 1;

    if (status & 0x80) {
        status &= ~0x80;
        _write_regs(DS3231_REG_STATUS, &status, 1);
    }

    /* 控制寄存器: 启用振荡器, 禁用中断 */
    uint8_t ctrl = 0x00;
    _write_regs(DS3231_REG_CONTROL, &ctrl, 1);

    return 0;
}

uint8_t ds3231_get_time(ds3231_time_t *t)
{
    if (!t) return 1;

    uint8_t buf[7];
    if (_read_regs(DS3231_REG_SECONDS, buf, 7) != 0)
        return 1;

    t->second = _bcd2dec(buf[0] & 0x7F);
    t->minute = _bcd2dec(buf[1] & 0x7F);

    if (buf[2] & 0x40) {
        /* 12 小时制 */
        uint8_t pm = (buf[2] & 0x20) ? 12 : 0;
        t->hour = _bcd2dec(buf[2] & 0x1F) + pm;
        if (t->hour == 12 && pm == 0) t->hour = 0;
        if (t->hour == 24) t->hour = 12;
    } else {
        /* 24 小时制 */
        t->hour = _bcd2dec(buf[2] & 0x3F);
    }

    t->day   = _bcd2dec(buf[3] & 0x07);
    t->date  = _bcd2dec(buf[4] & 0x3F);
    t->month = _bcd2dec(buf[5] & 0x1F);
    t->year  = _bcd2dec(buf[6]);

    return 0;
}

uint8_t ds3231_set_time(const ds3231_time_t *t)
{
    if (!t) return 1;

    uint8_t buf[7];
    buf[0] = _dec2bcd(t->second);
    buf[1] = _dec2bcd(t->minute);
    buf[2] = _dec2bcd(t->hour);     /* 24 小时制 */
    buf[3] = _dec2bcd(t->day);
    buf[4] = _dec2bcd(t->date);
    buf[5] = _dec2bcd(t->month);
    buf[6] = _dec2bcd(t->year);

    return _write_regs(DS3231_REG_SECONDS, buf, 7);
}

float ds3231_get_temperature(void)
{
    uint8_t buf[2];
    if (_read_regs(DS3231_REG_TEMP_MSB, buf, 2) != 0)
        return -999.0f;

    int16_t raw = ((int16_t)(int8_t)buf[0] << 2) | (buf[1] >> 6);
    return (float)raw * 0.25f;
}
