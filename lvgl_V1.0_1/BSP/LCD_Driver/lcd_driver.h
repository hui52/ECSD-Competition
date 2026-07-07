#ifndef _LCD_DRIVER_H_
#define _LCD_DRIVER_H_

#include "main.h"
#include "sdram_drv.h"


// 屏幕参数定义
#define LCD_WIDTH   1024
#define LCD_HEIGHT  600

// 常用颜色定义 (RGB565格式)
#define WHITE       0xFFFF
#define BLACK       0x0000
#define BLUE        0x001F
#define RED         0xF800
#define GREEN       0x07E0
#define CYAN        0x07FF
#define MAGENTA     0xF81F
#define YELLOW      0xFFE0
#define ORANGE      0xFC00
#define GRAY        0x8410
#define DARKGRAY    0x4208
#define LIGHTGRAY   0xC618

// RGB888转RGB565宏
#define RGB888_TO_RGB565(r, g, b) ((((r) & 0xF8) << 8) | (((g) & 0xFC) << 3) | (((b) & 0xF8) >> 3))

// 字体大小定义
#define FONT_SIZE_12    12
#define FONT_SIZE_16    16
#define FONT_SIZE_24    24
#define FONT_SIZE_32    32

// 基本绘图函数声明
void LCD_DrawPoint(uint16_t x, uint16_t y, uint16_t color);
uint16_t LCD_ReadPoint(uint16_t x, uint16_t y);
void LCD_Clear(uint16_t color);
void LCD_Fill(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color);
void LCD_DrawLine(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color);
void LCD_DrawRectangle(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color);
void LCD_DrawCircle(uint16_t x0, uint16_t y0, uint16_t r, uint16_t color);

// ASCII字符和字符串显示函数声明
void LCD_ShowChar(uint16_t x, uint16_t y, uint8_t chr, uint8_t size, uint16_t color, uint16_t bgcolor);
void LCD_ShowString(uint16_t x, uint16_t y, const char *str, uint8_t size, uint16_t color, uint16_t bgcolor);
void LCD_ShowNum(uint16_t x, uint16_t y, uint32_t num, uint8_t len, uint8_t size, uint16_t color, uint16_t bgcolor);
void LCD_ShowFloat(uint16_t x, uint16_t y, float num, uint8_t intlen, uint8_t declen, uint8_t size, uint16_t color, uint16_t bgcolor);

#endif
