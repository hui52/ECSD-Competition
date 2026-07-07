#ifndef _GT911_H_
#define _GT911_H_
 
#include "i2c.h"
#include "main.h"
#include <stdio.h>  
 
#define TOUCH_NUM 1
 
#if 0 
#define GT911_DEBUG
#endif
 
#if 1 
#define GT911_SET_CONFIG
#define GT911_X_MAX         1024          
#define GT911_Y_MAX         600           
#define GT911_TOUCH_NUM     TOUCH_NUM 
#define GT911_INT_MODE      1            
#define GT911_X2Y_SWAP      1          
#endif
 
/* ========== 引脚配置 ========== */
/* I2C 句柄 */
#define GT911_I2Cx              hi2c1

/* ?? 修正: 触摸屏 INT 接 PI6, RST 接 PI7 (原理图为准) */
#define GT911_INT_PORT          GPIOI       /* 原为 GPIOC, 错误! */
#define GT911_INT_PIN           GPIO_PIN_6  /* PI6 = IRQ */
#define GT911_RESET_PORT        GPIOI       /* 原为 GPIOC, 错误! */
#define GT911_RESET_PIN         GPIO_PIN_7  /* PI7 = RST */
 
/* GT911 I2C 地址 (7-bit 0x14, 8-bit 读写 0x28/0x29) */
#define GT911_CMD_WR_0x28       0X28    
#define GT911_CMD_RD_0x29       0X29    
 
/* GT911 寄存器 */
#define GT911_CTRL_REG_0x8040   0X8040  
#define GT911_CFGS_REG_0x8047   0X8047  
#define GT911_CHECK_REG_0x80FF  0X80FF 
#define GT911_PID_REG_0x8140    0X8140   
#define GT911_GSTID_REG_0x814E  0X814E 
#define GT911_TP1_REG_0x8150    0X8150   
#define GT911_TP2_REG_0x8158    0X8158   
#define GT911_TP3_REG_0x8160    0X8160   
#define GT911_TP4_REG_0x8168    0X8168   
#define GT911_TP5_REG_0x8170    0X8170   
 
typedef struct
{
    int tp_id[TOUCH_NUM];
    uint16_t tp_x[TOUCH_NUM];
    uint16_t tp_y[TOUCH_NUM];
    int tp_active[TOUCH_NUM];
} TouchPoint_t;
 
extern void GT911_init(void);
extern uint8_t GT911_Read_XY(uint16_t *point_x, uint16_t *point_y);
extern uint8_t GT911_Read_XY_multi(uint16_t *point_x, uint16_t *point_y);
extern TouchPoint_t GT911_Output_XY_multi(uint16_t *point_x, uint16_t *point_y, uint8_t Num); 
uint8_t GT911_Read_XY_State(void);
 
#endif /*_GT911_H_*/