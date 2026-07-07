#include "lcd_driver.h"
#include <string.h>
#include "lcdfont.h"
// ============================================================================
// 基本绘图函数实现 (保持不变)
// ============================================================================

void LCD_DrawPoint(uint16_t x, uint16_t y, uint16_t color)
{
    if (x >= LCD_WIDTH || y >= LCD_HEIGHT)
    {
        return;
    }
    LCD_BUFFER[y][x] = color;
}

uint16_t LCD_ReadPoint(uint16_t x, uint16_t y)
{
    if (x >= LCD_WIDTH || y >= LCD_HEIGHT)
    {
        return 0;
    }
    return LCD_BUFFER[y][x];
}

void LCD_Clear(uint16_t color)
{
    uint32_t index = 0;
    uint32_t totalpoint = LCD_WIDTH * LCD_HEIGHT;
    uint16_t *p = (uint16_t *)LCD_BUFFER;
    
    for (index = 0; index < totalpoint; index++)
    {
        p[index] = color;
    }
}

void LCD_Fill(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color)
{
    uint16_t i, j;
    
    if (x1 >= LCD_WIDTH) x1 = LCD_WIDTH - 1;
    if (y1 >= LCD_HEIGHT) y1 = LCD_HEIGHT - 1;
    if (x2 >= LCD_WIDTH) x2 = LCD_WIDTH - 1;
    if (y2 >= LCD_HEIGHT) y2 = LCD_HEIGHT - 1;
    
    if (x1 > x2)
    {
        i = x1; x1 = x2; x2 = i;
    }
    if (y1 > y2)
    {
        i = y1; y1 = y2; y2 = i;
    }
    
    for (i = y1; i <= y2; i++)
    {
        for (j = x1; j <= x2; j++)
        {
            LCD_BUFFER[i][j] = color;
        }
    }
}

void LCD_DrawLine(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color)
{
    int16_t dx, dy;
    int16_t sx, sy;
    int16_t err, e2;
    
    dx = (x2 > x1) ? (x2 - x1) : (x1 - x2);
    dy = (y2 > y1) ? (y2 - y1) : (y1 - y2);
    sx = (x1 < x2) ? 1 : -1;
    sy = (y1 < y2) ? 1 : -1;
    err = dx - dy;
    
    while (1)
    {
        LCD_DrawPoint(x1, y1, color);
        
        if (x1 == x2 && y1 == y2) break;
        
        e2 = 2 * err;
        if (e2 > -dy)
        {
            err -= dy;
            x1 += sx;
        }
        if (e2 < dx)
        {
            err += dx;
            y1 += sy;
        }
    }
}

void LCD_DrawRectangle(uint16_t x1, uint16_t y1, uint16_t x2, uint16_t y2, uint16_t color)
{
    LCD_DrawLine(x1, y1, x2, y1, color);
    LCD_DrawLine(x1, y1, x1, y2, color);
    LCD_DrawLine(x1, y2, x2, y2, color);
    LCD_DrawLine(x2, y1, x2, y2, color);
}

void LCD_DrawCircle(uint16_t x0, uint16_t y0, uint16_t r, uint16_t color)
{
    int16_t x = 0;
    int16_t y = r;
    int16_t d = 3 - 2 * r;
    
    while (x <= y)
    {
        LCD_DrawPoint(x0 + x, y0 + y, color);
        LCD_DrawPoint(x0 + y, y0 + x, color);
        LCD_DrawPoint(x0 - x, y0 + y, color);
        LCD_DrawPoint(x0 - y, y0 + x, color);
        LCD_DrawPoint(x0 + x, y0 - y, color);
        LCD_DrawPoint(x0 + y, y0 - x, color);
        LCD_DrawPoint(x0 - x, y0 - y, color);
        LCD_DrawPoint(x0 - y, y0 - x, color);
        
        if (d < 0)
        {
            d = d + 4 * x + 6;
        }
        else
        {
            d = d + 4 * (x - y) + 10;
            y--;
        }
        x++;
    }
}

// ============================================================================
// ASCII字符显示函数实现 (保持不变)
// ============================================================================

void LCD_ShowChar(uint16_t x, uint16_t y, uint8_t chr, uint8_t size, uint16_t color, uint16_t bgcolor)
{
    uint8_t temp, t, t1;
    uint16_t y0 = y;
    uint8_t csize = 0;
    uint8_t chr_index;
    
    if (chr < ' ' || chr > '~')
    {
        return;
    }
    
    chr_index = chr - ' ';
    
    if (size == FONT_SIZE_12)
    {
        csize = 12;
        for (t = 0; t < csize; t++)
        {
            temp = asc2_1206[chr_index][t];
            for (t1 = 0; t1 < 8; t1++)
            {
                if (temp & 0x80)
                    LCD_DrawPoint(x, y, color);
                else
                    LCD_DrawPoint(x, y, bgcolor);
                temp <<= 1;
                y++;
                if ((y - y0) == size)
                {
                    y = y0;
                    x++;
                    break;
                }
            }
        }
    }
    else if (size == FONT_SIZE_16)
    {
        csize = 16;
        for (t = 0; t < csize; t++)
        {
            temp = asc2_1608[chr_index][t];
            for (t1 = 0; t1 < 8; t1++)
            {
                if (temp & 0x80)
                    LCD_DrawPoint(x, y, color);
                else
                    LCD_DrawPoint(x, y, bgcolor);
                temp <<= 1;
                y++;
                if ((y - y0) == size)
                {
                    y = y0;
                    x++;
                    break;
                }
            }
        }
    }
    else if (size == FONT_SIZE_24)
    {
        csize = 36;
        for (t = 0; t < csize; t++)
        {
            temp = asc2_2412[chr_index][t];
            for (t1 = 0; t1 < 8; t1++)
            {
                if (temp & 0x80)
                    LCD_DrawPoint(x, y, color);
                else
                    LCD_DrawPoint(x, y, bgcolor);
                temp <<= 1;
                y++;
                if ((y - y0) == size)
                {
                    y = y0;
                    x++;
                    break;
                }
            }
        }
    }
    else if (size == FONT_SIZE_32)
    {
        csize = 64;
        for (t = 0; t < csize; t++)
        {
            temp = asc2_3216[chr_index][t];
            for (t1 = 0; t1 < 8; t1++)
            {
                if (temp & 0x80)
                    LCD_DrawPoint(x, y, color);
                else
                    LCD_DrawPoint(x, y, bgcolor);
                temp <<= 1;
                y++;
                if ((y - y0) == size)
                {
                    y = y0;
                    x++;
                    break;
                }
            }
        }
    }
}

void LCD_ShowString(uint16_t x, uint16_t y, const char *str, uint8_t size, uint16_t color, uint16_t bgcolor)
{
    uint16_t x0 = x;
    uint8_t char_width;
    
    if (size == FONT_SIZE_12)
    {
        char_width = 6;
    }
    else if (size == FONT_SIZE_16)
    {
        char_width = 8;
    }
    else if (size == FONT_SIZE_24)
    {
        char_width = 12;
    }
    else if (size == FONT_SIZE_32)
    {
        char_width = 16;
    }
    else
    {
        char_width = 6;
    }
    
    while (*str != '\0')
    {
        if (x > LCD_WIDTH - char_width)
        {
            x = x0;
            y += size;
        }
        
        if (y > LCD_HEIGHT - size)
        {
            break;
        }
        
        LCD_ShowChar(x, y, *str, size, color, bgcolor);
        x += char_width;
        str++;
    }
}

static uint32_t mypow(uint8_t m, uint8_t n)
{
    uint32_t result = 1;
    while (n--)
    {
        result *= m;
    }
    return result;
}

void LCD_ShowNum(uint16_t x, uint16_t y, uint32_t num, uint8_t len, uint8_t size, uint16_t color, uint16_t bgcolor)
{
    uint8_t t, temp;
    uint8_t enshow = 0;
    uint8_t char_width;
    
    if (size == FONT_SIZE_12)
    {
        char_width = 6;
    }
    else if (size == FONT_SIZE_16)
    {
        char_width = 8;
    }
    else if (size == FONT_SIZE_24)
    {
        char_width = 12;
    }
    else if (size == FONT_SIZE_32)
    {
        char_width = 16;
    }
    else
    {
        char_width = 6;
    }
    
    for (t = 0; t < len; t++)
    {
        temp = (num / mypow(10, len - t - 1)) % 10;
        
        if (enshow == 0 && t < (len - 1))
        {
            if (temp == 0)
            {
                LCD_ShowChar(x + char_width * t, y, ' ', size, color, bgcolor);
                continue;
            }
            else
            {
                enshow = 1;
            }
        }
        
        LCD_ShowChar(x + char_width * t, y, temp + '0', size, color, bgcolor);
    }
}

void LCD_ShowFloat(uint16_t x, uint16_t y, float num, uint8_t intlen, uint8_t declen, uint8_t size, uint16_t color, uint16_t bgcolor)
{
    uint8_t t;
    uint32_t intpart;
    uint32_t decpart;
    uint8_t char_width;
    
    if (size == FONT_SIZE_12)
    {
        char_width = 6;
    }
    else if (size == FONT_SIZE_16)
    {
        char_width = 8;
    }
    else if (size == FONT_SIZE_24)
    {
        char_width = 12;
    }
    else if (size == FONT_SIZE_32)
    {
        char_width = 16;
    }
    else
    {
        char_width = 6;
    }
    
    if (num < 0)
    {
        LCD_ShowChar(x, y, '-', size, color, bgcolor);
        x += char_width;
        num = -num;
    }
    
    intpart = (uint32_t)num;
    decpart = (uint32_t)((num - intpart) * mypow(10, declen));
    
    LCD_ShowNum(x, y, intpart, intlen, size, color, bgcolor);
    x += char_width * intlen;
    
    LCD_ShowChar(x, y, '.', size, color, bgcolor);
    x += char_width;
    
    for (t = 0; t < declen; t++)
    {
        LCD_ShowChar(x + char_width * t, y, (decpart / mypow(10, declen - t - 1)) % 10 + '0', size, color, bgcolor);
    }
}

