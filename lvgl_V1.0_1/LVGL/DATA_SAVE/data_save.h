/**
 * @file data_save.h
 * @brief ?????????? - W25Q256 ?? SPI Flash (32MB)
 *
 * ?›¥???? (??? Flash ??? 2MB: 0x1E00000 ~ 0x1FFFFFF):
 *   - ????: 0x1E00000, 4KB (1????????), ?›¥???????????
 *   - ??????: 0x1E01000 ~ 0x1FFFFFF, ? 2044KB
 *
 * ?????? 1664 ??? (data_record_t), ??? 1 ???????? (4KB) ????
 * ????? 511 ?????
 */

#ifndef DATA_SAVE_H
#define DATA_SAVE_H

#ifdef __cplusplus
extern "C" {
#endif

#include <stdint.h>

/*====================
 *      DEFINES
 *====================*/
#define DATA_SAVE_MAGIC         0x55545356UL   /* "UTSV" */
#define DATA_WAVE_POINTS        800
#define DATA_CH_COUNT           12

/* ?›¥???? (W25Q256 ??? 2MB) */
#define DSAVE_DIR_ADDR          0x1E00000UL    /* ?????????? */
#define DSAVE_DATA_ADDR         0x1E01000UL    /* ???????????? */
#define DSAVE_RECORD_SPACING    4096           /* ??????? 4KB (?????????) */
#define DSAVE_MAX_RECORDS       511            /* (0x1FFFFFF - 0x1E01000 + 1) / 4096 */

/*====================
 *  ERROR CODES
 *====================*/
typedef enum {
    DSAVE_OK = 0,
    DSAVE_ERR_FLASH,
    DSAVE_ERR_FULL,
    DSAVE_ERR_NO_DATA,
    DSAVE_ERR_BAD_INDEX,
    DSAVE_ERR_NOT_INIT,
} dsave_err_t;

/*====================
 *  BINARY RECORD
 *====================*/
typedef struct {
    uint32_t magic;             /* 0x55545356 */
    uint8_t  active_ch;
    uint8_t  year;
    uint8_t  month;
    uint8_t  day;
    uint8_t  hour;
    uint8_t  minute;
    uint8_t  second;
    uint8_t  reserved;
    float    sound_speed;
} data_header_t;               /* 16 bytes */

typedef struct {
    data_header_t hdr;
    float    thickness[DATA_CH_COUNT];      /* 48 bytes */
    int16_t  wave[DATA_WAVE_POINTS];        /* 1600 bytes */
} data_record_t;               /* 1664 bytes total */

typedef struct {
    uint32_t magic;             /* 0x44495256 "DIRV" */
    uint16_t count;
    uint16_t reserved;
} dsave_dir_t;

#define DSAVE_DIR_MAGIC         0x44495256UL

/*====================
 *  FUNCTION PROTOS
 *====================*/
dsave_err_t data_save_init(void);
uint16_t    data_save_get_count(void);
uint16_t    data_save_get_max(void);
uint8_t     data_save_is_ready(void);
dsave_err_t data_save_store(const data_record_t *record);
dsave_err_t data_save_load(uint16_t index, data_record_t *record);
dsave_err_t data_save_delete(uint16_t index);
dsave_err_t data_save_clear_all(void);

#ifdef __cplusplus
}
#endif

#endif /* DATA_SAVE_H */