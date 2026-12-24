<!-- SPDX-License-Identifier: MIT -->
# CPLD pins: MacPi and the PiStorm Rev B

> **MacPi keeps the PiStorm Rev B's pins for the 54 signals they share, but it is not a drop-in match.** Pin 70 has another job, and nine
> more pins are in use. **Never load a PiStorm file into MacPi, or a MacPi file into a PiStorm.** The chip is the same EPM240, so
> it would load without an error.

**Pin 70 is the dangerous one.** On a Rev B it is /BGACK, which PiStorm-type firmware for a Macintosh SE pulls low. On a MacPi 512Ke build it is wired to the
SCSI chip's DRQ output, so the two would pull against each other.

The MacPi SE card uses the same chip with a completely different pin list. Its files don't belong here either.

If you compile firmware for this board, take the pins from
`MacPi_512_CPLD_pins.qsf` or `MacPi_Plus_CPLD_pins.qsf` in the [release](https://github.com/Builder68/MacPi/releases).
Both match the compiled files.

## What differs

| Pin | PiStorm Rev B | MacPi, 512Ke build | MacPi, Plus build |
|---|---|---|---|
| 51 | `CLK_SEL` | Not used | Not used |
| 68 | `M68K_HALT_n` | Not used | Not used |
| 70 | `M68K_BGACK_n` | `M68K_SCSI_DRQ`, the SCSI chip's DRQ (input) | Not used |
| 83 | Not used | `LED_ACT` | `LED_ACT` |
| 84 | Not used | `SCSI_CS_n` | Not used |
| 85 | Not used | `SCSI_DACK_n` | Not used |
| 86 | Not used | `SCSI_IOR_n` | Not used |
| 87 | Not used | `SCSI_IOW_n` | Not used |
| 89 | Not used | `SCSI_A0` | Not used |
| 91 | Not used | `SCSI_A1` | Not used |
| 92 | Not used | `SCSI_A2` | Not used |
| 95 | Not used | `SCSI_RESET_n` | Not used |
| 99, 100 | `M68K_C1`, `M68K_C3` | Not used | Not used |

## What is the same

### Pi data, address and control

| Signal | Pin on all three |
|---|---|
| `PI_A[0]` | 27 |
| `PI_A[1]` | 28 |
| `PI_CLK` | 12 |
| `PI_D[0]` | 2 |
| `PI_D[1]` | 3 |
| `PI_D[2]` | 4 |
| `PI_D[3]` | 5 |
| `PI_D[4]` | 6 |
| `PI_D[5]` | 7 |
| `PI_D[6]` | 26 |
| `PI_D[7]` | 21 |
| `PI_D[8]` | 17 |
| `PI_D[9]` | 16 |
| `PI_D[10]` | 20 |
| `PI_D[11]` | 8 |
| `PI_D[12]` | 15 |
| `PI_D[13]` | 14 |
| `PI_D[14]` | 19 |
| `PI_D[15]` | 18 |
| `PI_IPL_ZERO` | 33 |
| `PI_RD` | 35 |
| `PI_RESET` | 34 |
| `PI_TXN_IN_PROGRESS` | 30 |
| `PI_WR` | 29 |

### Latches

| Signal | Pin on all three |
|---|---|
| `LTCH_A_0` | 44 |
| `LTCH_A_8` | 42 |
| `LTCH_A_16` | 47 |
| `LTCH_A_24` | 48 |
| `LTCH_A_OE_n` | 43 |
| `LTCH_D_RD_L` | 49 |
| `LTCH_D_RD_OE_n` | 38 |
| `LTCH_D_RD_U` | 50 |
| `LTCH_D_WR_L` | 40 |
| `LTCH_D_WR_OE_n` | 41 |
| `LTCH_D_WR_U` | 36 |

### Macintosh bus

| Signal | Pin on all three |
|---|---|
| `M68K_AS_n` | 72 |
| `M68K_BERR_n` | 55 |
| `M68K_BG_n` | 71 |
| `M68K_BR_n` | 69 |
| `M68K_CLK` | 62 |
| `M68K_DTACK_n` | 76 |
| `M68K_E` | 53 |
| `M68K_FC[0]` | 66 |
| `M68K_FC[1]` | 64 |
| `M68K_FC[2]` | 57 |
| `M68K_IPL_n[0]` | 56 |
| `M68K_IPL_n[1]` | 58 |
| `M68K_IPL_n[2]` | 61 |
| `M68K_LDS_n` | 74 |
| `M68K_RESET_n` | 67 |
| `M68K_RW` | 75 |
| `M68K_UDS_n` | 73 |
| `M68K_VMA_n` | 52 |
| `M68K_VPA_n` | 54 |

The Rev B's pins are from the PiStorm's own pin file,
[`rtl/pistorm.qsf`](https://github.com/captain-amygdala/pistorm/blob/main/rtl/pistorm.qsf).
