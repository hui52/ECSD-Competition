#ifndef __CHINESE_FONT_H
#define __CHINESE_FONT_H

#include "main.h"

// 中文字库字体大小定义
#define CHINESE_FONT_12     12  // 12x12点阵
#define CHINESE_FONT_16     16  // 16x16点阵
#define CHINESE_FONT_24     24  // 24x24点阵
#define CHINESE_FONT_32     32  // 32x32点阵

// 中文字库数据结构
typedef struct
{
    const char *index;          // 汉字索引(UTF-8编码)
    const unsigned char *data;  // 点阵数据
} Chinese_TypeDef;

// 中文字库声明
extern const Chinese_TypeDef Chinese_Table_12[];  // 12x12字库
extern const Chinese_TypeDef Chinese_Table_16[];  // 16x16字库
extern const Chinese_TypeDef Chinese_Table_24[];  // 24x24字库
extern const Chinese_TypeDef Chinese_Table_32[];  // 32x32字库

extern const unsigned int Chinese_Table_12_Size;
extern const unsigned int Chinese_Table_16_Size;
extern const unsigned int Chinese_Table_24_Size;
extern const unsigned int Chinese_Table_32_Size;

#endif
