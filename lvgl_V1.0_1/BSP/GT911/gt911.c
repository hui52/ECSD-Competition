#include "gt911.h"

/* ?? 关键: 缩短 I2C 超时, 从 0xFF (255ms) 改为 5ms
 *    避免触摸异常时, 每次读取卡死 LVGL, CPU 飙到 100% */
#define GT911_I2C_TIMEOUT       5       /* ms */

/* 在线状态: 0 = 不在线, 1 = 在线
 * 不在线时直接返回, 不再尝试 I2C, 避免持续超时拖累 CPU */
static uint8_t s_gt911_online = 0;

static void GT911_WriteReg(uint16_t _usRegAddr, uint8_t *_pRegBuf, uint8_t _ucLen)
{
    HAL_I2C_Mem_Write(&GT911_I2Cx, GT911_CMD_WR_0x28, _usRegAddr, I2C_MEMADD_SIZE_16BIT, _pRegBuf, _ucLen, GT911_I2C_TIMEOUT);
}
 
static uint8_t GT911_ReadReg(uint16_t _usRegAddr, uint8_t *_pRegBuf, uint8_t _ucLen)
{
    return HAL_I2C_Mem_Read(&GT911_I2Cx, GT911_CMD_RD_0x29, _usRegAddr, I2C_MEMADD_SIZE_16BIT, _pRegBuf, _ucLen, GT911_I2C_TIMEOUT);
}

static void GT911_Address_Config(void)
{
    GPIO_InitTypeDef GPIO_InitStruct = {0};

    /* ?? 关键: 使能 GPIOI 时钟 (原代码用 PC, 错的;
     *    即使原来对了, CubeMX 也未必在这里使能 GPIOI) */
    __HAL_RCC_GPIOI_CLK_ENABLE();

    /* 配置 RST 引脚为推挽输出 */
    GPIO_InitStruct.Pin = GT911_RESET_PIN;
    GPIO_InitStruct.Mode = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStruct.Pull = GPIO_PULLUP;
    GPIO_InitStruct.Speed = GPIO_SPEED_FREQ_LOW;
    HAL_GPIO_Init(GT911_RESET_PORT, &GPIO_InitStruct);

    /* 配置 INT 引脚为推挽输出 (用于复位时序选择地址) */
    GPIO_InitStruct.Pin = GT911_INT_PIN;
    GPIO_InitStruct.Mode = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStruct.Pull = GPIO_PULLUP;
    GPIO_InitStruct.Speed = GPIO_SPEED_FREQ_LOW;
    HAL_GPIO_Init(GT911_INT_PORT, &GPIO_InitStruct);

    /* I2C 地址选择时序 (选择 0x28/0x29):
     *   1. RST 拉低
     *   2. INT 拉低 (RST 低期间 INT 低 → 0x28; INT 高 → 0xBA)
     *      —— 注意: GT911 数据手册里这个时序是反的, 实测以板厂为准
     *      —— 多数 GT911 这样接 0x28 即可
     *   3. 等待 10ms
     *   4. RST 拉高
     *   5. 等待 50~100ms 让芯片启动
     */
    HAL_GPIO_WritePin(GT911_RESET_PORT, GT911_RESET_PIN, GPIO_PIN_RESET);
    HAL_GPIO_WritePin(GT911_INT_PORT, GT911_INT_PIN, GPIO_PIN_RESET);
    HAL_Delay(10);
    HAL_GPIO_WritePin(GT911_INT_PORT, GT911_INT_PIN, GPIO_PIN_SET);
    HAL_Delay(1);
    HAL_GPIO_WritePin(GT911_RESET_PORT, GT911_RESET_PIN, GPIO_PIN_SET);
    HAL_Delay(10);

    /* 将 INT 引脚切回输入 (后续作为触摸中断输入) */
    GPIO_InitStruct.Pin = GT911_INT_PIN;
    GPIO_InitStruct.Mode = GPIO_MODE_INPUT;
    GPIO_InitStruct.Pull = GPIO_NOPULL;
    GPIO_InitStruct.Speed = GPIO_SPEED_FREQ_LOW;
    HAL_GPIO_Init(GT911_INT_PORT, &GPIO_InitStruct);

    HAL_Delay(100);   /* 等芯片稳定 */

#if defined GT911_DEBUG
    uint8_t GT911_DEBUG_chip_id[4] = {0};
    GT911_ReadReg(GT911_PID_REG_0x8140, GT911_DEBUG_chip_id, 4);
    printf("GT911 ID: %c %c %c %c\n",
           GT911_DEBUG_chip_id[0], GT911_DEBUG_chip_id[1],
           GT911_DEBUG_chip_id[2], GT911_DEBUG_chip_id[3]);
#endif
}
 
static void GT911_Software_Reset(void)
{
    uint8_t _temp = 2;
    GT911_WriteReg(GT911_CTRL_REG_0x8040, &_temp, 1);
}
 
static void GT911_Set_Read_XY_status(void)
{
    uint8_t _temp = 0;
    GT911_WriteReg(GT911_CTRL_REG_0x8040, &_temp, 1);
}
 
#if defined GT911_SET_CONFIG
/* 配置数据保留原样 */
unsigned char GT911_800x480_config[] = {
    0x41, 0x20, 0x03, 0xE0, 0x01, 0x05, 0x0D, 0x00, 0x01, 0x08,
    0x28, 0x05, 0x50, 0x32, 0x03, 0x05, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x8B, 0x2B, 0x0E,
    0x54, 0x56, 0xEB, 0x04, 0x00, 0x00, 0x02, 0x01, 0x02, 0x1D,
    0x00, 0x01, 0x00, 0x00, 0x00, 0x03, 0x64, 0x32, 0x00, 0x00,
    0x00, 0x48, 0x7E, 0x94, 0xC5, 0x02, 0x07, 0x00, 0x00, 0x04,
    0x8A, 0x4C, 0x00, 0x7E, 0x55, 0x00, 0x74, 0x5F, 0x00, 0x6C,
    0x6A, 0x00, 0x63, 0x77, 0x00, 0x63, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x1C, 0x1A, 0x18, 0x16, 0x14, 0x12, 0x10, 0x0E,
    0x0C, 0x0A, 0x08, 0x06, 0x04, 0x02, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x02, 0x04, 0x06, 0x08, 0x0A, 0x0C, 0x0F,
    0x10, 0x12, 0x13, 0x16, 0x18, 0x1C, 0x1D, 0x1E, 0x1F, 0x20,
    0x21, 0x22, 0x24, 0x26, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x80, 0x01};
 
static void GT911_Send_Config(void)
{
    uint8_t buf = 0;
    uint8_t Reg_Num = sizeof(GT911_800x480_config);
 
    GT911_800x480_config[1] = GT911_X_MAX & 0xff;
    GT911_800x480_config[2] = GT911_X_MAX >> 8;
    GT911_800x480_config[3] = GT911_Y_MAX & 0xff;
    GT911_800x480_config[4] = GT911_Y_MAX >> 8;
    GT911_800x480_config[5] = GT911_TOUCH_NUM;
    GT911_800x480_config[6] = (GT911_X2Y_SWAP << 3) | (1 << 2) | GT911_INT_MODE;
 
    for (uint8_t i = 0; i < (Reg_Num-2); i++)
        buf += GT911_800x480_config[i];
    buf = (~buf) + 1;
    GT911_800x480_config[Reg_Num - 2] = buf;
 
    GT911_WriteReg(GT911_CFGS_REG_0x8047, (uint8_t *)GT911_800x480_config, sizeof(GT911_800x480_config));
}
#endif

/**
 * 初始化 GT911
 */
void GT911_init(void)
{
    /* 1. 复位 + 选地址 + 配置 GPIO */
    GT911_Address_Config();

    /* 2. ? 关键: I2C 在线检测
     *    如果触摸芯片不在线 (硬件故障/虚焊), 直接标记离线, 后续 LVGL 调用快速返回
     *    避免每次触摸读取都卡 I2C 超时 */
    s_gt911_online = 0;
    for (int i = 0; i < 3; i++) {
        if (HAL_I2C_IsDeviceReady(&GT911_I2Cx, GT911_CMD_WR_0x28, 2, 50) == HAL_OK) {
            s_gt911_online = 1;
            break;
        }
        HAL_Delay(10);
    }

    if (!s_gt911_online) {
        /* 不在线, 不再继续 I2C 操作 */
#if defined GT911_DEBUG
        printf("GT911 NOT FOUND on I2C!\n");
#endif
        return;
    }

    /* 3. 在线, 执行软件复位和配置 */
    GT911_Software_Reset();
    HAL_Delay(50);

#if defined GT911_SET_CONFIG
    GT911_Send_Config();
#endif
    HAL_Delay(50);

    GT911_Set_Read_XY_status();
}
 
/**
 * 读取触摸状态
 */
uint8_t GT911_Read_XY_State(void)
{
    /* ? 关键: 离线快速返回, 不再尝试 I2C, 避免拖累 CPU */
    if (!s_gt911_online) return 0;

    uint8_t touch_state = 0;
    uint8_t touch_flag = 0;
    uint8_t touch_number = 0;
    uint8_t reg_reset = 0;
 
    uint8_t i2c_state = GT911_ReadReg(GT911_GSTID_REG_0x814E, &touch_state, 1);
    touch_flag = touch_state & 0x80;
    touch_number = touch_state & 0x0F;
 
    if (i2c_state != HAL_OK)
    {
        /* I2C 通信失败 → 标记离线, 下次直接跳过, 不再死循环重试 */
        s_gt911_online = 0;
        return 0;
    }
    
    if (touch_flag == 0x80 && touch_number > 0 && touch_number < 6)
        return touch_number;
 
    GT911_WriteReg(GT911_GSTID_REG_0x814E, &reg_reset, 1);
    return 0;
}
 
uint8_t GT911_Read_XY(uint16_t *point_x, uint16_t *point_y)
{ 
    uint8_t reg_reset = 0;
    uint8_t touch_point[4];
    uint8_t touch_number = GT911_Read_XY_State();
    
    if (touch_number > 0)
    {
        GT911_ReadReg(GT911_TP1_REG_0x8150, touch_point, 4);
        *point_x = (touch_point[1] << 8) | touch_point[0];
        *point_y = (touch_point[3] << 8) | touch_point[2];
    } 
    else
    {
        *point_x = 0;
        *point_y = 0;
    } 
    if (s_gt911_online)
        GT911_WriteReg(GT911_GSTID_REG_0x814E, &reg_reset, 1);
    return touch_number;
}

uint8_t GT911_Read_XY_multi(uint16_t *point_x, uint16_t *point_y)
{
    uint8_t reg_reset = 0;
    uint8_t touch_point[4];
    uint8_t touch_num = 0;

    for (int i = 0; i < TOUCH_NUM; i++) {
        point_x[i] = 0;
        point_y[i] = 0;
    }
    touch_num = GT911_Read_XY_State();

    for (int i = 0; i < touch_num; i++) {
        GT911_ReadReg(GT911_TP1_REG_0x8150 + i * 8, touch_point, 4);
        point_x[i] = (touch_point[1] << 8) | touch_point[0];
        point_y[i] = (touch_point[3] << 8) | touch_point[2];
    }
    if (s_gt911_online)
        GT911_WriteReg(GT911_GSTID_REG_0x814E, &reg_reset, 1);
    return touch_num;
}

TouchPoint_t GT911_Output_XY_multi(uint16_t *point_x, uint16_t *point_y, uint8_t Num)
{
    static TouchPoint_t temp = {0};
    TouchPoint_t Out_touch_point = {0};
    
    if (Num > 0) {
        TouchPoint_t Read_touch_point = {0};
        for (int i = 0; i < TOUCH_NUM; i++) {
            Read_touch_point.tp_x[i] = point_x[i];
            Read_touch_point.tp_y[i] = point_y[i];
        }
        for (int i = 0; i < TOUCH_NUM; i++) {
            temp.tp_active[i] = 0;
            Read_touch_point.tp_active[i] = 0;
            Read_touch_point.tp_id[i] = -1;
            temp.tp_id[i] = i;
        }
        int count = 0;
        for (int i = 0; i < TOUCH_NUM; i++) {
            for (int j = count; j < Num; j++) {
                if (temp.tp_x[i] - 25 <= Read_touch_point.tp_x[j] &&
                    Read_touch_point.tp_x[j] <= temp.tp_x[i] + 25 &&
                    temp.tp_y[i] - 25 <= Read_touch_point.tp_y[j] &&
                    Read_touch_point.tp_y[j] <= temp.tp_y[i] + 25) {
                    temp.tp_active[i] = 1;
                    Read_touch_point.tp_active[j] = 1;
                    Read_touch_point.tp_id[j] = i;
                    count++;
                    break;
                }
            }
        }
        count = 0;
        for (int i = 0; i < TOUCH_NUM; i++) {
            if (temp.tp_active[i] == 0) {
                for (int j = count; j < TOUCH_NUM; j++) {
                    if (Read_touch_point.tp_id[j] == -1) {
                        Read_touch_point.tp_id[j] = i;
                        count++;
                        break;
                    }
                }
            }
        }
        count = 0;
        for (int i = 0; i < TOUCH_NUM; i++) {
            if (Read_touch_point.tp_active[i] == 1) {
                for (int j = count; j < TOUCH_NUM; j++) {
                    if (temp.tp_active[j] == 1) {
                        temp.tp_x[j] = Read_touch_point.tp_x[i];
                        temp.tp_y[j] = Read_touch_point.tp_y[i];
                        count++;
                        break;
                    }
                }
            }
        }
        for (int i = 0; i < TOUCH_NUM; i++) {
            if (temp.tp_active[i] == 0) {
                temp.tp_x[i] = 0;
                temp.tp_y[i] = 0;
            }
        }
        Out_touch_point = temp;
        for (int i = 0; i < TOUCH_NUM; i++) {
            if (Read_touch_point.tp_active[i] == 0) {
                temp.tp_x[Read_touch_point.tp_id[i]] = Read_touch_point.tp_x[i];
                temp.tp_y[Read_touch_point.tp_id[i]] = Read_touch_point.tp_y[i];
            }
        }
    }
    return Out_touch_point;
}