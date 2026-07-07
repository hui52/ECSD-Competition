#include "sdram_drv.h"

uint16_t 	LCD_BUFFER[600][1024] __attribute__((at(0XC0000000)));

uint8_t SDRAM_Send_Cmd(uint8_t bankx,uint8_t cmd,uint8_t refresh,uint16_t regval)
{
    uint32_t target_bank=0;
    FMC_SDRAM_CommandTypeDef Command;

    if(bankx==0) target_bank=FMC_SDRAM_CMD_TARGET_BANK1;
    else if(bankx==1) target_bank=FMC_SDRAM_CMD_TARGET_BANK2;
    Command.CommandMode=cmd;
    Command.CommandTarget=target_bank;
    Command.AutoRefreshNumber=refresh;
    Command.ModeRegisterDefinition=regval;
    if(HAL_SDRAM_SendCommand(&hsdram1,&Command,0XFFFF)==HAL_OK)
    {
        return 0;
    }
    else return 1;
}

void SDRAM_Initialization_Sequence(void)
{
	uint32_t temp=0;

    SDRAM_Send_Cmd(0,FMC_SDRAM_CMD_CLK_ENABLE,1,0);
    HAL_Delay(1);
	SDRAM_Send_Cmd(0,FMC_SDRAM_CMD_PALL,1,0);
    SDRAM_Send_Cmd(0,FMC_SDRAM_CMD_AUTOREFRESH_MODE,8,0);
	temp=(uint32_t)SDRAM_MODEREG_BURST_LENGTH_1       | \
              SDRAM_MODEREG_BURST_TYPE_SEQUENTIAL   |	\
              SDRAM_MODEREG_CAS_LATENCY_2           |	\
              SDRAM_MODEREG_OPERATING_MODE_STANDARD |  \
              SDRAM_MODEREG_WRITEBURST_MODE_SINGLE;
    SDRAM_Send_Cmd(0,FMC_SDRAM_CMD_LOAD_MODE,1,temp);
	HAL_SDRAM_ProgramRefreshRate(&hsdram1,677);
}   
