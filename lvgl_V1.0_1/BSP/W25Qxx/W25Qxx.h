/**
 * @file w25qxx.h
 * @brief W25Q256 SPI Flash 驱动 - STM32H743 + SPI4
 *
 * W25Q256: 32MB, 512 个扇区(64KB/扇区), 8192 个子扇区(4KB/子扇区)
 * 接口: SPI4 (PE2=SCK, PE5=MISO, PE6=MOSI, PE3=CS 软件控制)
 *
 * 注意: W25Q256 容量 > 16MB, 需要使用 4 字节地址模式 (32-bit address)
 */

#ifndef W25QXX_H
#define W25QXX_H

#ifdef __cplusplus
extern "C" {
#endif

#include <stdint.h>

/*====================
 *    CHIP DEFINES
 *====================*/
#define W25Q256_FLASH_SIZE          (32 * 1024 * 1024)   /* 32 MB */
#define W25Q256_PAGE_SIZE           256
#define W25Q256_SUBSECTOR_SIZE      4096                  /* 4KB 子扇区 */
#define W25Q256_SECTOR_SIZE         (64 * 1024)           /* 64KB 扇区 */
#define W25Q256_SUBSECTOR_COUNT     (W25Q256_FLASH_SIZE / W25Q256_SUBSECTOR_SIZE)

/* 兼容旧代码的别名 (data_save.c 用) */
#define W25Q128_FLASH_SIZE          W25Q256_FLASH_SIZE
#define W25Q128_PAGE_SIZE           W25Q256_PAGE_SIZE
#define W25Q128_SUBSECTOR_SIZE      W25Q256_SUBSECTOR_SIZE
#define W25Q128_SECTOR_SIZE         W25Q256_SECTOR_SIZE

/* W25Qxx 命令 */
#define W25X_WriteEnable            0x06
#define W25X_WriteDisable           0x04
#define W25X_ReadStatusReg1         0x05
#define W25X_ReadStatusReg2         0x35
#define W25X_ReadStatusReg3         0x15
#define W25X_WriteStatusReg1        0x01
#define W25X_WriteStatusReg2        0x31
#define W25X_WriteStatusReg3        0x11
#define W25X_PageProgram            0x02
#define W25X_SubSectorErase_4K      0x20
#define W25X_SectorErase_64K        0xD8
#define W25X_ChipErase              0xC7
#define W25X_ReadData               0x03
#define W25X_FastRead               0x0B
#define W25X_ReadJEDEC_ID           0x9F
#define W25X_ReadDeviceID           0xAB
#define W25X_EnableReset            0x66
#define W25X_Reset                  0x99
#define W25X_Enter4ByteAddr         0xB7                /* W25Q256 进入 4 字节地址模式 */
#define W25X_Exit4ByteAddr          0xE9
#define W25X_ReadStatusReg3_W25Q256 0x15

/* 状态寄存器位 */
#define W25X_SR1_BUSY               0x01
#define W25X_SR1_WEL                0x02
#define W25X_SR2_QE                 0x02
#define W25X_SR3_ADS                0x01                /* SR3 bit0: 当前地址模式 (1=4Byte) */

/*====================
 *    ERROR CODES
 *====================*/
typedef enum {
    W25Q_OK = 0,
    W25Q_ERR_INIT,
    W25Q_ERR_TIMEOUT,
    W25Q_ERR_WRITE,
    W25Q_ERR_ERASE,
    W25Q_ERR_READ,
} w25q_err_t;

/*====================
 *    PUBLIC API
 *====================*/

w25q_err_t w25qxx_init(void);
uint32_t   w25qxx_read_id(void);
w25q_err_t w25qxx_read(uint32_t addr, uint8_t *buf, uint32_t len);
w25q_err_t w25qxx_write(uint32_t addr, const uint8_t *buf, uint32_t len);
w25q_err_t w25qxx_erase_subsector(uint32_t addr);
w25q_err_t w25qxx_erase_sector(uint32_t addr);
w25q_err_t w25qxx_erase_chip(void);
w25q_err_t w25qxx_wait_busy(uint32_t timeout_ms);

#ifdef __cplusplus
}
#endif

#endif /* W25QXX_H */
