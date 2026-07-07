/**
 * @file w25qxx.c
 * @brief W25Q256 SPI Flash 驱动实现 (基于 SPI4, 软件 CS)
 */

#include "w25qxx.h"
#include "spi.h"
#include "main.h"
#include <string.h>

/*====================
 *  CS / SPI HELPERS
 *====================*/
#define CS_LOW()    HAL_GPIO_WritePin(SPI4_CS_GPIO_Port, SPI4_CS_Pin, GPIO_PIN_RESET)
#define CS_HIGH()   HAL_GPIO_WritePin(SPI4_CS_GPIO_Port, SPI4_CS_Pin, GPIO_PIN_SET)

#define SPI_TIMEOUT_MS  1000

/* 收发一个字节 (全双工) */
static uint8_t _spi_rw(uint8_t tx)
{
    uint8_t rx = 0xFF;
    HAL_SPI_TransmitReceive(&hspi4, &tx, &rx, 1, SPI_TIMEOUT_MS);
    return rx;
}

/* 仅发送 */
static HAL_StatusTypeDef _spi_tx(const uint8_t *buf, uint32_t len)
{
    /* 大块数据可能需要分段, 但 HAL 内部会处理 */
    return HAL_SPI_Transmit(&hspi4, (uint8_t *)buf, len, 5000);
}

/* 仅接收 (发送 0xFF 时钟) */
static HAL_StatusTypeDef _spi_rx(uint8_t *buf, uint32_t len)
{
    memset(buf, 0xFF, len);
    return HAL_SPI_TransmitReceive(&hspi4, buf, buf, len, 5000);
}

/* 发送命令 + 24/32-bit 地址 */
static void _send_cmd_addr(uint8_t cmd, uint32_t addr, uint8_t use_4byte)
{
    _spi_rw(cmd);
    if (use_4byte) {
        _spi_rw((addr >> 24) & 0xFF);
    }
    _spi_rw((addr >> 16) & 0xFF);
    _spi_rw((addr >> 8)  & 0xFF);
    _spi_rw(addr & 0xFF);
}

/*====================
 *  BASIC OPS
 *====================*/

static void _write_enable(void)
{
    CS_LOW();
    _spi_rw(W25X_WriteEnable);
    CS_HIGH();
}

static uint8_t _read_sr1(void)
{
    uint8_t sr;
    CS_LOW();
    _spi_rw(W25X_ReadStatusReg1);
    sr = _spi_rw(0xFF);
    CS_HIGH();
    return sr;
}

static uint8_t _read_sr(uint8_t cmd)
{
    uint8_t sr;
    CS_LOW();
    _spi_rw(cmd);
    sr = _spi_rw(0xFF);
    CS_HIGH();
    return sr;
}

w25q_err_t w25qxx_wait_busy(uint32_t timeout_ms)
{
    uint32_t t0 = HAL_GetTick();
    while ((_read_sr1() & W25X_SR1_BUSY)) {
        if ((HAL_GetTick() - t0) > timeout_ms)
            return W25Q_ERR_TIMEOUT;
    }
    return W25Q_OK;
}

uint32_t w25qxx_read_id(void)
{
    uint8_t id[3] = {0};
    CS_LOW();
    _spi_rw(W25X_ReadJEDEC_ID);
    id[0] = _spi_rw(0xFF);
    id[1] = _spi_rw(0xFF);
    id[2] = _spi_rw(0xFF);
    CS_HIGH();
    return ((uint32_t)id[0] << 16) | ((uint32_t)id[1] << 8) | id[2];
}

/*====================
 *  INIT
 *====================*/

/* W25Q256 容量 > 16MB, 必须使用 4 字节地址模式 */
static uint8_t s_use_4byte_addr = 1;

w25q_err_t w25qxx_init(void)
{
    /* 复位芯片 */
    CS_LOW();  _spi_rw(W25X_EnableReset); CS_HIGH();
    CS_LOW();  _spi_rw(W25X_Reset);       CS_HIGH();
    HAL_Delay(20);

    if (w25qxx_wait_busy(1000) != W25Q_OK)
        return W25Q_ERR_INIT;

    /* 验证 ID:
     *   W25Q128 = 0xEF4018
     *   W25Q256 = 0xEF4019  (实际你装的就是这个)
     *   W25Q512 = 0xEF4020
     */
    uint32_t id = w25qxx_read_id();
    if ((id & 0xFF0000) != 0xEF0000) {
        return W25Q_ERR_INIT;
    }

    /* 判断是否需要 4 字节地址模式 (>= W25Q256) */
    uint8_t capacity = id & 0xFF;   /* 0x18=128M-bit, 0x19=256M-bit */
    s_use_4byte_addr = (capacity >= 0x19) ? 1 : 0;

    if (s_use_4byte_addr) {
        _write_enable();
        CS_LOW();
        _spi_rw(W25X_Enter4ByteAddr);
        CS_HIGH();
        w25qxx_wait_busy(100);
    }

    return W25Q_OK;
}

/*====================
 *  READ
 *====================*/

w25q_err_t w25qxx_read(uint32_t addr, uint8_t *buf, uint32_t len)
{
    if (!buf || len == 0) return W25Q_ERR_READ;

    CS_LOW();
    /* Fast Read 0x0B: cmd + addr(3/4B) + 1 dummy + data */
    _send_cmd_addr(W25X_FastRead, addr, s_use_4byte_addr);
    _spi_rw(0xFF);   /* dummy byte */

    if (_spi_rx(buf, len) != HAL_OK) {
        CS_HIGH();
        return W25Q_ERR_READ;
    }
    CS_HIGH();
    return W25Q_OK;
}

/*====================
 *  WRITE
 *====================*/

static w25q_err_t _page_program(uint32_t addr, const uint8_t *buf, uint16_t len)
{
    _write_enable();

    CS_LOW();
    _send_cmd_addr(W25X_PageProgram, addr, s_use_4byte_addr);
    HAL_StatusTypeDef st = _spi_tx(buf, len);
    CS_HIGH();

    if (st != HAL_OK) return W25Q_ERR_WRITE;

    /* 等待编程完成 (单页典型 0.7ms, 最大 3ms) */
    return w25qxx_wait_busy(100);
}

w25q_err_t w25qxx_write(uint32_t addr, const uint8_t *buf, uint32_t len)
{
    if (!buf || len == 0) return W25Q_ERR_WRITE;

    while (len > 0) {
        uint16_t page_remain = W25Q256_PAGE_SIZE - (uint16_t)(addr % W25Q256_PAGE_SIZE);
        uint16_t write_len = (len < page_remain) ? (uint16_t)len : page_remain;

        w25q_err_t ret = _page_program(addr, buf, write_len);
        if (ret != W25Q_OK) return ret;

        addr += write_len;
        buf  += write_len;
        len  -= write_len;
    }
    return W25Q_OK;
}

/*====================
 *  ERASE
 *====================*/

w25q_err_t w25qxx_erase_subsector(uint32_t addr)
{
    _write_enable();
    CS_LOW();
    _send_cmd_addr(W25X_SubSectorErase_4K, addr, s_use_4byte_addr);
    CS_HIGH();
    return w25qxx_wait_busy(1000);
}

w25q_err_t w25qxx_erase_sector(uint32_t addr)
{
    _write_enable();
    CS_LOW();
    _send_cmd_addr(W25X_SectorErase_64K, addr, s_use_4byte_addr);
    CS_HIGH();
    return w25qxx_wait_busy(5000);
}

w25q_err_t w25qxx_erase_chip(void)
{
    _write_enable();
    CS_LOW();
    _spi_rw(W25X_ChipErase);
    CS_HIGH();
    return w25qxx_wait_busy(400000);   /* W25Q256 全片擦除最大 ~400s */
}
