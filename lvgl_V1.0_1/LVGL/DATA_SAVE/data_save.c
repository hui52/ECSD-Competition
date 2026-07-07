/**
 * @file data_save.c
 * @brief W25Q256 ?????????? (SPI ?·Ú)
 *
 * §Õ??????: ?????????? ?? §Õ???? ?? ??????
 * ???????: ??? w25qxx_read ?? RAM ??????
 */

#include "data_save.h"
#include "w25qxx.h"
#include <string.h>

/*====================
 *  STATIC VARIABLES
 *====================*/
static uint16_t s_count = 0;
static uint8_t  s_ready = 0;

/*====================
 *  INTERNAL HELPERS
 *====================*/
static inline uint32_t _record_addr(uint16_t index)
{
    return DSAVE_DATA_ADDR + (uint32_t)index * DSAVE_RECORD_SPACING;
}

static dsave_err_t _read_dir(dsave_dir_t *dir)
{
    if (w25qxx_read(DSAVE_DIR_ADDR, (uint8_t *)dir, sizeof(dsave_dir_t)) != W25Q_OK)
        return DSAVE_ERR_FLASH;
    return DSAVE_OK;
}

static dsave_err_t _write_dir(const dsave_dir_t *dir)
{
    if (w25qxx_erase_subsector(DSAVE_DIR_ADDR) != W25Q_OK)
        return DSAVE_ERR_FLASH;
    if (w25qxx_write(DSAVE_DIR_ADDR, (const uint8_t *)dir, sizeof(dsave_dir_t)) != W25Q_OK)
        return DSAVE_ERR_FLASH;
    return DSAVE_OK;
}

/*====================
 *  PUBLIC API
 *====================*/

dsave_err_t data_save_init(void)
{
    if (w25qxx_init() != W25Q_OK) {
        s_ready = 0;
        return DSAVE_ERR_FLASH;
    }

    dsave_dir_t dir;
    if (_read_dir(&dir) != DSAVE_OK) {
        s_ready = 0;
        return DSAVE_ERR_FLASH;
    }

    if (dir.magic == DSAVE_DIR_MAGIC && dir.count <= DSAVE_MAX_RECORDS) {
        s_count = dir.count;
    } else {
        dir.magic = DSAVE_DIR_MAGIC;
        dir.count = 0;
        dir.reserved = 0;
        _write_dir(&dir);
        s_count = 0;
    }

    s_ready = 1;
    return DSAVE_OK;
}

uint16_t data_save_get_count(void) { return s_count; }
uint16_t data_save_get_max(void)   { return DSAVE_MAX_RECORDS; }
uint8_t  data_save_is_ready(void)  { return s_ready; }

dsave_err_t data_save_store(const data_record_t *record)
{
    if (!s_ready) return DSAVE_ERR_NOT_INIT;
    if (!record)  return DSAVE_ERR_NO_DATA;
    if (s_count >= DSAVE_MAX_RECORDS) return DSAVE_ERR_FULL;

    uint32_t addr = _record_addr(s_count);

    if (w25qxx_erase_subsector(addr) != W25Q_OK)
        return DSAVE_ERR_FLASH;

    if (w25qxx_write(addr, (const uint8_t *)record, sizeof(data_record_t)) != W25Q_OK)
        return DSAVE_ERR_FLASH;

    s_count++;
    dsave_dir_t dir;
    dir.magic = DSAVE_DIR_MAGIC;
    dir.count = s_count;
    dir.reserved = 0;
    if (_write_dir(&dir) != DSAVE_OK) {
        s_count--;
        return DSAVE_ERR_FLASH;
    }

    return DSAVE_OK;
}

dsave_err_t data_save_load(uint16_t index, data_record_t *record)
{
    if (!s_ready)  return DSAVE_ERR_NOT_INIT;
    if (!record)   return DSAVE_ERR_NO_DATA;
    if (index >= s_count) return DSAVE_ERR_BAD_INDEX;

    uint32_t addr = _record_addr(index);

    if (w25qxx_read(addr, (uint8_t *)record, sizeof(data_record_t)) != W25Q_OK)
        return DSAVE_ERR_FLASH;

    if (record->hdr.magic != DATA_SAVE_MAGIC)
        return DSAVE_ERR_NO_DATA;

    return DSAVE_OK;
}

dsave_err_t data_save_delete(uint16_t index)
{
    if (!s_ready) return DSAVE_ERR_NOT_INIT;
    if (index >= s_count) return DSAVE_ERR_BAD_INDEX;

    /* Shift all records after `index` forward by one slot:
     *   for i in [index, s_count-2]: record[i] = record[i+1]
     *
     * Uses a static record buffer (1664 B) to avoid huge stack usage.
     */
    static data_record_t tmp_record;

    for (uint16_t i = index; i < (uint16_t)(s_count - 1); i++) {
        uint32_t src_addr = _record_addr((uint16_t)(i + 1));
        uint32_t dst_addr = _record_addr(i);

        /* read record i+1 */
        if (w25qxx_read(src_addr, (uint8_t *)&tmp_record, sizeof(tmp_record)) != W25Q_OK)
            return DSAVE_ERR_FLASH;

        /* erase slot i then write */
        if (w25qxx_erase_subsector(dst_addr) != W25Q_OK)
            return DSAVE_ERR_FLASH;
        if (w25qxx_write(dst_addr, (const uint8_t *)&tmp_record, sizeof(tmp_record)) != W25Q_OK)
            return DSAVE_ERR_FLASH;
    }

    /* erase the last (now duplicated) slot */
    uint32_t last_addr = _record_addr((uint16_t)(s_count - 1));
    if (w25qxx_erase_subsector(last_addr) != W25Q_OK)
        return DSAVE_ERR_FLASH;

    /* update directory */
    s_count--;
    dsave_dir_t dir;
    dir.magic = DSAVE_DIR_MAGIC;
    dir.count = s_count;
    dir.reserved = 0;
    if (_write_dir(&dir) != DSAVE_OK) {
        s_count++;   /* rollback in-memory count if dir write fails */
        return DSAVE_ERR_FLASH;
    }

    return DSAVE_OK;
}

dsave_err_t data_save_clear_all(void)
{
    if (!s_ready) return DSAVE_ERR_NOT_INIT;

    dsave_dir_t dir;
    dir.magic = DSAVE_DIR_MAGIC;
    dir.count = 0;
    dir.reserved = 0;

    if (_write_dir(&dir) != DSAVE_OK)
        return DSAVE_ERR_FLASH;

    s_count = 0;
    return DSAVE_OK;
}