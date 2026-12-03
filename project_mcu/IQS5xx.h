// IQS5xx.h
// IQS5xx B000 firmware header (IQS550 / IQS572 / IQS525)
// Updated to the current IQS5xx-B000 datasheet.
//
// Notes:
//   - All register addresses are 16-bit, sent high byte first.
//   - Multi-byte values are stored high byte first.
//   - E2 = part of the stored (non-volatile) configuration, loaded at boot.
//     Writes over I2C change the live copy only and are lost on reset.

#ifndef __IQS5XX_H
#define __IQS5XX_H


//*****************************************************************************
//
//! ----------------------    IQS5xx-B000 I2C / DEVICE CONSTANTS     ----------
//
//*****************************************************************************

#define IQS5xx_ADDR				0x74	// 7-bit I2C address
#define IQS5xx_ADDR_W			0xE8
#define IQS5xx_ADDR_R			0xE9
#define END_WINDOW				0xEEEE	// write any 1 byte here, then STOP, to close the comms window
//
//! ProductNumber values
//
#define IQS550_PRODUCT_NUM		40
#define IQS572_PRODUCT_NUM		58
#define IQS525_PRODUCT_NUM		52
#define B000_PROJECT_NUM		15
//
//! BLStatus values
//
#define BL_AVAILABLE			0xA5
#define BL_NOT_AVAILABLE		0xEE


//*****************************************************************************
//
//! ----------------------    IQS5xx-B000 BIT DEFINITIONS     -----------------
//
//*****************************************************************************

//
//! GestureEvents0 bit definitions
//
#define SWIPE_Y_NEG				0x20
#define SWIPE_Y_POS				0x10
#define SWIPE_X_POS				0x08
#define SWIPE_X_NEG				0x04
#define TAP_AND_HOLD			0x02
#define SINGLE_TAP				0x01
//
//! GesturesEvents1 bit definitions
//
#define ZOOM					0x04
#define SCROLL					0x02
#define TWO_FINGER_TAP			0x01
//
//! SystemInfo0 bit definitions
//
#define	SHOW_RESET				0x80
#define	ALP_REATI_OCCURRED		0x40
#define	ALP_ATI_ERROR			0x20
#define	REATI_OCCURRED			0x10
#define	ATI_ERROR				0x08
#define	CHARGING_MODE_2			0x04
#define CHARGING_MODE_1			0x02
#define	CHARGING_MODE_0			0x01
#define CHARGING_MODE_MASK		0x07
//
//! SystemInfo0 CHARGING_MODE values (also used by SystemControl0 MODE_SELECT)
//
#define MODE_ACTIVE				0x00
#define MODE_IDLE_TOUCH			0x01
#define MODE_IDLE				0x02
#define MODE_LP1				0x03
#define MODE_LP2				0x04
//
//! SystemInfo1 bit definitions
//
#define	SWITCH_STATE			0x20
#define	SNAP_TOGGLE				0x10
#define	RR_MISSED				0x08
#define	TOO_MANY_FINGERS		0x04
#define PALM_DETECT				0x02
#define	TP_MOVEMENT				0x01
//
//! SystemControl0 bit definitions
//
#define ACK_RESET				0x80
#define AUTO_ATI				0x20
#define ALP_RESEED				0x10
#define RESEED					0x08
#define MODE_SELECT_2			0x04
#define MODE_SELECT_1			0x02
#define MODE_SELECT_0			0x01
#define MODE_SELECT_MASK		0x07
//
//! SystemControl1 bit definitions
//
#define IQS_RESET				0x02	// was RESET; renamed to avoid CMSIS FlagStatus clash
#define SUSPEND					0x01
//
//! SystemConfig0 bit definitions
//
#define MANUAL_CONTROL			0x80
#define SETUP_COMPLETE			0x40
#define WDT_ENABLE				0x20
#define SW_INPUT_EVENT			0x10
#define ALP_REATI				0x08
#define REATI					0x04
#define SW_INPUT_SELECT			0x02	// was IO_WAKEUP_SELECT
#define SW_INPUT				0x01	// was IO_WAKE
//
//! SystemConfig1 bit definitions
//
#define PROX_EVENT				0x80
#define TOUCH_EVENT				0x40
#define SNAP_EVENT				0x20
#define ALP_PROX_EVENT			0x10
#define REATI_EVENT				0x08
#define TP_EVENT				0x04
#define GESTURE_EVENT			0x02
#define EVENT_MODE				0x01
//
//! FilterSettings0 bit definitions
//
#define ALP_COUNT_FILTER		0x08
#define IIR_SELECT				0x04
#define MAV_FILTER				0x02
#define IIR_FILTER				0x01
//
//! ALPChannelSetup0 bit definitions
//
#define CHARGE_TYPE				0x80
#define RX_GROUP				0x40
#define PROX_REV				0x20
#define ALP_ENABLE				0x10
//
//! RxToTx bit definitions (IQS525 / IQS572)
//
#define RX7_TX2					0x80
#define RX6_TX3					0x40
#define RX5_TX4					0x20
#define RX4_TX5					0x10
#define RX3_TX6					0x08
#define RX2_TX7					0x04
#define RX1_TX8					0x02
#define RX0_TX9					0x01
//
//! HardwareSettingsA bit definitions
//
#define ND_ENABLE				0x20
#define RX_FLOAT				0x04
//
//! HardwareSettingsB bit definitions
//
#define CK_FREQ_2				0x40
#define CK_FREQ_1				0x20
#define CK_FREQ_0				0x10
#define ANA_DEAD_TIME			0x02
#define INCR_PHASE				0x01
//
//! HardwareSettingsC bit definitions
//
#define STAB_TIME_1				0x80
#define STAB_TIME_0				0x40
#define OPAMP_BIAS_1			0x20
#define OPAMP_BIAS_0			0x10
#define VTRIP_3					0x08
#define VTRIP_2					0x04
#define VTRIP_1					0x02
#define VTRIP_0					0x01
//
//! HardwareSettingsD bit definitions
//
#define UPLEN_2					0x40
#define UPLEN_1					0x20
#define UPLEN_0					0x10
#define PASSLEN_2				0x04
#define PASSLEN_1				0x02
#define PASSLEN_0				0x01
//
//! XYConfig0 bit definitions
//
#define PALM_REJECT				0x08
#define SWITCH_XY_AXIS			0x04
#define FLIP_Y					0x02
#define FLIP_X					0x01
//
//! SFGestureEnable bit definitions
//
#define SWIPE_Y_MINUS_EN		0x20
#define SWIPE_Y_PLUS_EN			0x10
#define SWIPE_X_PLUS_EN			0x08
#define SWIPE_X_MINUS_EN		0x04
#define TAP_AND_HOLD_EN			0x02
#define SINGLE_TAP_EN			0x01
//
//! MFGestureEnable bit definitions
//
#define ZOOM_EN					0x04
#define SCROLL_EN				0x02
#define TWO_FINGER_TAP_EN		0x01

//*****************************************************************************
//
//! ------------------    IQS5xx-B000 MEMORY MAP REGISTERS    ------------------
//
//*****************************************************************************

/******************** DEVICE INFO REGISTERS ***************************/
#define ProductNumber_adr		0x0000	//(READ)			//2 BYTES;
#define ProjectNumber_adr		0x0002	//(READ)			//2 BYTES;
#define MajorVersion_adr		0x0004	//(READ)
#define MinorVersion_adr		0x0005	//(READ)
#define BLStatus_adr			0x0006	//(READ)
/******************** ************************* ***************************/
#define MaxTouch_adr			0x000B	//(READ)			//max touch column / row
#define PrevCycleTime_adr		0x000C	//(READ)			//ms
/******************** GESTURES AND EVENT STATUS REGISTERS ***************************/
#define GestureEvents0_adr		0x000D	//(READ)
#define GestureEvents1_adr		0x000E	//(READ)
#define SystemInfo0_adr			0x000F	//(READ)
#define SystemInfo1_adr			0x0010	//(READ)
/******************** XY DATA REGISTERS ***************************/
#define NoOfFingers_adr			0x0011	//(READ)
#define RelativeX_adr			0x0012	//(READ)			//2 BYTES; signed
#define RelativeY_adr			0x0014	//(READ)			//2 BYTES; signed
/******************** INDIVIDUAL FINGER DATA ***************************/
#define AbsoluteX_adr			0x0016	//(READ) 2 BYTES	//ADD 0x0007 FOR FINGER 2; 0x000E FOR FINGER 3; 0x0015 FOR FINGER 4 AND 0x001C FOR FINGER 5
#define AbsoluteY_adr			0x0018	//(READ) 2 BYTES	//ADD 0x0007 FOR FINGER 2; 0x000E FOR FINGER 3; 0x0015 FOR FINGER 4 AND 0x001C FOR FINGER 5
#define TouchStrength_adr		0x001A	//(READ) 2 BYTES	//ADD 0x0007 FOR FINGER 2; 0x000E FOR FINGER 3; 0x0015 FOR FINGER 4 AND 0x001C FOR FINGER 5
#define Area_adr				0x001C	//(READ)			//ADD 0x0007 FOR FINGER 2; 0x000E FOR FINGER 3; 0x0015 FOR FINGER 4 AND 0x001C FOR FINGER 5
#define FingerOffset			0x0007	//bytes per finger: finger n (0-4) = base + n * FingerOffset
/******************** CHANNEL STATUS REGISTERS ***************************/
#define ProxStatus_adr			0x0039	//(READ)			//32 BYTES;
#define TouchStatus_adr			0x0059	//(READ)			//30 BYTES;
#define SnapStatus_adr			0x0077	//(READ)			//30 BYTES;
/******************** DATA STREAMING REGISTERS ***************************/
#define Counts_adr				0x0095	//(READ)			//300 BYTES;
#define Delta_adr				0x01C1	//(READ)			//300 BYTES;
#define ALPCount_adr			0x02ED	//(READ)			//2 BYTES;
#define ALPIndivCounts_adr		0x02EF	//(READ)			//20 BYTES;
#define References_adr			0x0303	//(READ/WRITE)		//300 BYTES;
#define ALPLTA_adr				0x042F	//(READ/WRITE)		//2 BYTES;
/******************** SYSTEM CONTROL REGISTERS ***************************/
#define SystemControl0_adr		0x0431	//(READ/WRITE)
#define SystemControl1_adr		0x0432	//(READ/WRITE)
/******************** ATI SETTINGS REGISTERS ***************************/
#define ALPATIComp_adr			0x0435	//(READ/WRITE)		//10 BYTES;
#define	ATICompensation_adr		0x043F	//(READ/WRITE)		//150 BYTES;
#define ATICAdjust_adr			0x04D5	//(READ/WRITE/E2)	//150 BYTES; signed
#define GlobalATIC_adr			0x056B	//(READ/WRITE/E2)
#define ALPATIC_adr				0x056C	//(READ/WRITE/E2)
#define ATITarget_adr			0x056D	//(READ/WRITE/E2)	//2 BYTES;
#define ALPATITarget_adr		0x056F	//(READ/WRITE/E2)	//2 BYTES;
#define RefDriftLimit_adr		0x0571	//(READ/WRITE/E2)
#define ALPLTADriftLimit_adr	0x0572	//(READ/WRITE/E2)
#define ReATILowerLimit_adr		0x0573	//(READ/WRITE/E2)
#define ReATIUpperLimit_adr		0x0574	//(READ/WRITE/E2)
#define MaxCountLimit_adr		0x0575	//(READ/WRITE/E2)	//2 BYTES;
#define ReATIRetryTime_adr		0x0577	//(READ/WRITE/E2)	//s
/******************** TIMING SETTINGS REGISTERS ***************************/
#define ActiveRR_adr			0x057A	//(READ/WRITE/E2)	//2 BYTES; ms
#define	IdleTouchRR_adr			0x057C	//(READ/WRITE/E2)	//2 BYTES; ms
#define	IdleRR_adr				0x057E	//(READ/WRITE/E2)	//2 BYTES; ms
#define	LP1RR_adr				0x0580	//(READ/WRITE/E2)	//2 BYTES; ms
#define	LP2RR_adr				0x0582	//(READ/WRITE/E2)	//2 BYTES; ms
#define	ActiveTimeout_adr		0x0584	//(READ/WRITE/E2)	//s; 255 = never
#define IdleTouchTimeout_adr	0x0585	//(READ/WRITE/E2)	//s; 255 = never
#define	IdleTimeout_adr			0x0586	//(READ/WRITE/E2)	//s; 255 = never
#define	LP1Timeout_adr			0x0587	//(READ/WRITE/E2)	//x 20 s; 255 = never
#define	RefUpdateTime_adr		0x0588	//(READ/WRITE/E2)	//s
#define	SnapTimeout_adr			0x0589	//(READ/WRITE/E2)	//s
#define	I2CTimeout_adr			0x058A	//(READ/WRITE/E2)	//ms
/******************** SYSTEM CONFIG REGISTERS ***************************/
#define SystemConfig0_adr		0x058E	//(READ/WRITE/E2)
#define SystemConfig1_adr		0x058F	//(READ/WRITE/E2)
/******************** THRESHOLD SETTINGS REGISTERS ***************************/
#define SnapThreshold_adr		0x0592	//(READ/WRITE/E2)	//2 BYTES;
#define	ProxThreshold_adr		0x0594	//(READ/WRITE/E2)
#define	ALPProxThreshold_adr	0x0595	//(READ/WRITE/E2)
#define	GlobalTouchSet_adr		0x0596	//(READ/WRITE/E2)
#define	GlobalTouchClear_adr	0x0597	//(READ/WRITE/E2)
#define	IndivTouchAdjust_adr	0x0598	//(READ/WRITE/E2)	//150 BYTES;
#define MinCountReATI_adr		0x062E	//(READ/WRITE/E2)
/******************** FILTER SETTINGS REGISTERS ***************************/
#define	FilterSettings0_adr		0x0632	//(READ/WRITE/E2)
#define	XYStaticBeta_adr		0x0633	//(READ/WRITE/E2)
#define	ALPCountBeta_adr		0x0634	//(READ/WRITE/E2)
#define	ALP1LTABeta_adr			0x0635	//(READ/WRITE/E2)
#define	ALP2LTABeta_adr			0x0636	//(READ/WRITE/E2)
#define	DynamicBottomBeta_adr	0x0637	//(READ/WRITE/E2)
#define	DynamicLowerSpeed_adr	0x0638	//(READ/WRITE/E2)
#define	DynamicUpperSpeed_adr	0x0639	//(READ/WRITE/E2)	//2 BYTES;
/******************** CHANNEL SET UP (RX-TX MAPPING) REGISTERS ***************************/
#define	TotalRx_adr				0x063D	//(READ/WRITE/E2)
#define	TotalTx_adr				0x063E	//(READ/WRITE/E2)
#define	RxMapping_adr			0x063F	//(READ/WRITE/E2)	//10 BYTES; first byte = first column
#define	TxMapping_adr			0x0649	//(READ/WRITE/E2)	//15 BYTES; first byte = first row
#define	ALPChannelSetup0_adr	0x0658	//(READ/WRITE/E2)
#define	ALPRxSelect_adr			0x0659	//(READ/WRITE/E2)	//2 BYTES; Rx9-Rx8, Rx7-Rx0
#define	ALPTxSelect_adr			0x065B	//(READ/WRITE/E2)	//2 BYTES; Tx14-Tx8, Tx7-Tx0
#define RxToTx_adr				0x065D	//(READ/WRITE/E2)	//IQS525 / IQS572 only
/******************** HARDWARE SETTINGS REGISTERS ***************************/
#define	HardwareSettingsA_adr	0x065F	//(READ/WRITE/E2)
#define	HardwareSettingsB1_adr	0x0660	//(READ/WRITE/E2)
#define	HardwareSettingsB2_adr	0x0661	//(READ/WRITE/E2)	//ALP
#define	HardwareSettingsC1_adr	0x0662	//(READ/WRITE/E2)
#define	HardwareSettingsC2_adr	0x0663	//(READ/WRITE/E2)	//ALP
#define	HardwareSettingsD1_adr	0x0664	//(READ/WRITE/E2)
#define	HardwareSettingsD2_adr	0x0665	//(READ/WRITE/E2)	//ALP
/******************** XY CONFIG REGISTERS ***************************/
#define	XYConfig0_adr			0x0669	//(READ/WRITE/E2)
#define	MaxMultitouches_adr		0x066A	//(READ/WRITE/E2)	//1-5
#define	FingerSplitFactor_adr	0x066B	//(READ/WRITE/E2)
#define	PalmRejectThreshold_adr	0x066C	//(READ/WRITE/E2)
#define	PalmRejectTimeout_adr	0x066D	//(READ/WRITE/E2)	//x 32 ms
#define	XResolution_adr			0x066E	//(READ/WRITE/E2)	//2 BYTES;
#define	YResolution_adr			0x0670	//(READ/WRITE/E2)	//2 BYTES;
#define	StationaryTouchThr_adr	0x0672	//(READ/WRITE/E2)
/*********************************************************************/
#define	DefaultReadAdr_adr		0x0675	//(READ/WRITE/E2)	//2 BYTES;
#define	ExportFileVer_adr		0x0677	//(READ/WRITE)		//2 BYTES; identifies the stored configuration
/******************** DEBOUNCE SETTING REGISTERS ***************************/
#define	ProxDb_adr				0x0679	//(READ/WRITE/E2)
#define	TouchSnapDb_adr			0x067A	//(READ/WRITE/E2)
/******************** CHANNEL CONFIG REGISTERS ***************************/
#define	ActiveChannels_adr		0x067B	//(READ/WRITE/E2)	//30 BYTES;
#define	SnapChannels_adr		0x0699	//(READ/WRITE/E2)	//30 BYTES;
/******************** GESTURE SETTING REGISTERS ***************************/
#define	SFGestureEnable_adr		0x06B7	//(READ/WRITE/E2)
#define	MFGestureEnable_adr		0x06B8	//(READ/WRITE/E2)
#define	TapTime_adr				0x06B9	//(READ/WRITE/E2)	//2 BYTES; ms
#define	TapDistance_adr			0x06BB	//(READ/WRITE/E2)	//2 BYTES; px
#define HoldTime_adr			0x06BD	//(READ/WRITE/E2)	//2 BYTES; ms
#define	SwipeInitTime_adr		0x06BF	//(READ/WRITE/E2)	//2 BYTES; ms
#define	SwipeInitDistance_adr	0x06C1	//(READ/WRITE/E2)	//2 BYTES; px
#define	SwipeConsTime_adr		0x06C3	//(READ/WRITE/E2)	//2 BYTES; ms (old header had 0x06C2)
#define	SwipeConsDistance_adr	0x06C5	//(READ/WRITE/E2)	//2 BYTES; px
#define	SwipeAngle_adr			0x06C7	//(READ/WRITE/E2)	//64 * tan(angle)
#define	ScrollInitDistance_adr	0x06C8	//(READ/WRITE/E2)	//2 BYTES; px
#define	ScrollAngle_adr			0x06CA	//(READ/WRITE/E2)	//64 * tan(angle)
#define	ZoomInitDistance_adr	0x06CB	//(READ/WRITE/E2)	//2 BYTES; px
#define	ZoomConsDistance_adr	0x06CD	//(READ/WRITE/E2)	//2 BYTES; px
/******************** UNIQUE ID ***************************/
#define	UniqueID_adr			0xF000	//(READ)			//12 BYTES;


// Prototype functions

#include <stdint.h>

int  read_IQS5xx(uint16_t address, uint8_t * data, uint16_t n);
int  write_IQS5xx(uint16_t address, uint16_t data);
int  wait_rdy_IQS5xx(uint32_t timeout_ms);
int  end_window_IQS5xx(void);
int  init_IQS5xx(void);
void reset_IQS5xx(void);

// Channel grid: the IQS550 supports up to 10 Rx x 15 Tx.
#define IQS5xx_MAX_RX  10
#define IQS5xx_MAX_TX  15

// Pad size (TotalRx, TotalTx) read during init_IQS5xx().
void size_IQS5xx(uint8_t * n_rx, uint8_t * n_tx);
// Read every channel's delta into delta[tx][rx]. Call inside a comms window.
int  read_delta_IQS5xx(int16_t delta[IQS5xx_MAX_TX][IQS5xx_MAX_RX]);
// Number of fingers and finger 1's absolute X/Y. Call inside a comms window.
// x and y are only meaningful when *fingers > 0.
int  read_xy_IQS5xx(uint8_t * fingers, uint16_t * x, uint16_t * y);

#endif