#!/usr/bin/env python3
# Restrict the q6asm frontend DAIs to S16_LE: 24-bit on this tract is
# reproducibly ~40 dB too quiet with the TAS2562 amps.
p = "/usr/src/linux-7.0.0-sm8150/sound/soc/qcom/qdsp6/q6asm-dai.c"
s = open(p).read()

old_hw = """	.formats =              (SNDRV_PCM_FMTBIT_S16_LE |
				SNDRV_PCM_FMTBIT_S24_LE),
	.rates =                SNDRV_PCM_RATE_8000_192000,"""
new_hw = """	.formats =              SNDRV_PCM_FMTBIT_S16_LE,
	.rates =                SNDRV_PCM_RATE_8000_192000,"""
assert s.count(old_hw) == 1, s.count(old_hw)
s = s.replace(old_hw, new_hw)

old_dai = """			.formats = (SNDRV_PCM_FMTBIT_S16_LE |		\\
					SNDRV_PCM_FMTBIT_S24_LE),	\\
			.channels_min = 1,				\\
			.channels_max = 8,				\\"""
new_dai = """			.formats = SNDRV_PCM_FMTBIT_S16_LE,		\\
			.channels_min = 1,				\\
			.channels_max = 8,				\\"""
assert s.count(old_dai) == 1, s.count(old_dai)
s = s.replace(old_dai, new_dai)

open(p, "w").write(s)
print("patched")
