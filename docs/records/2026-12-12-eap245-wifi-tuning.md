# EAP245 v3 Wi-Fi throughput investigation

**Date:** 2026-12-12
**Device:** TP-Link EAP245 v3 / EAP265 HD v1 at `10.11.0.100`
**Firmware:** OpenWrt 25.12.6, Linux 6.12.112
**Goal:** improve Wi-Fi throughput and stability; compare every change against a measured control group.

## Setup

- AP: QCA9563 single-core MIPS, 128 MB RAM.
- 5 GHz: ath10k-ct, QCA9984 (QCA9990), 3x3, `ch36 VHT80`, `txpower 13 dBm`.
- 2.4 GHz: ath9k, QCA9560, 3x3, `ch6 HT20`, `txpower 17 dBm`.
- Wired: AP `eth0` at 1000/full → RB5009 → R5C.
- iperf3 server: NanoPi R5C `10.11.0.103`, wired 1G, same VLAN.
- Client: MacBook Pro, Broadcom 2x2 802.11ac, `ch36 80 MHz`, RSSI about -45 dBm.
- Management: AP reached over `CH-Admin` (VLAN 11). Radio changes were done with a recovery path via Ethernet VLAN 11.

## Initial observations (control group)

**Direction erratum:** Earlier runs below retain their original labels. The original command legend reversed client upload and download; without the raw invocations, do not use those labels to attribute a bottleneck. Use the direction-verified retest below.

Baseline before any radio/config change, 20 s runs, 3 s omitted warm-up:

| Test                  |               Result |
| --------------------- | -------------------: |
| 5 GHz down, 4 streams | 390 / 394 / 397 Mbps |
| 5 GHz down, 1 stream  | 419 / 397 / 418 Mbps |
| 5 GHz up, 4 streams   | 218 / 215 / 206 Mbps |
| 5 GHz up, 1 stream    | 171 / 166 / 134 Mbps |

Other baseline facts:

- AP CPU during download: **86–100% softirq**, 6% idle. The AP is CPU-bound.
- AP→client TX reported **400 Mbps VHT-MCS9 40 MHz NSS2**; client→AP RX **866 Mbps VHT-MCS9 80 MHz NSS2**. The TX width never became 80 MHz.
- 2.4 GHz: ~37.5% channel busy over the prior 9.8 days; IoT devices at MCS7, some transmitting at 6 Mbps.
- Wired path validated: AP `eth0` 1000/full, R5C wired 1G.
- TV was initially on 2.4 GHz (144 Mbps PHY), not 5 GHz.
- `media.cianfr.one` resolves to a remote Jellyfin server at `185.242.182.76`; TV traffic is WAN, not LAN.

Measurements vary by about 5–10% between runs and with 5 GHz airtime sharing; medians were used.

## Options tested

- [x] Safe 5 GHz config batch: `noscan=1`, `ieee80211h=0`, beamforming flags off.
- [x] 5 GHz `txpower` 13 → 20 dBm.
- [x] AQL threshold tuning, airtime fairness off, ath10k RC max PER threshold.
- [x] 5 GHz channel 149 via CSA (80 MHz).
- [x] 2.4 GHz channel 6 → 11.
- [x] Force TV to 5 GHz via 2.4 guest MAC deny.
- [x] Mainline ath10k driver + firmware 20261019.
- [x] CT full-htt firmware.
- [x] Jumbo frames evaluation.
- [x] Hardware-offload/legacy-driver investigation.
- [x] Stock firmware research (5.3.3).

## Option details

### 1. Safe 5 GHz config batch

**Changed**

```sh
uci set wireless.radio0.noscan=1
uci set wireless.radio1.noscan=1
uci set wireless.radio0.ieee80211h=0
uci set wireless.radio0.su_beamformer=0
uci set wireless.radio0.su_beamformee=0
uci set wireless.radio0.mu_beamformer=0
uci set wireless.radio0.mu_beamformee=0
uci commit wireless
wifi reload
```

**Outcome**

- No measurable throughput change: still about 388–398 Mbps down / ~220 Mbps up.
- TX remained 400 Mbps at 40 MHz.
- Kept `noscan=1` and `ieee80211h=0` (non-DFS ch36) and beamforming flags off. The firmware reports “TXBF not supported” in its TPC stats, so advertising those flags was pointless.

### 2. 5 GHz transmit power 13 → 20 dBm

**Changed**

`uci set wireless.radio0.txpower=20`; runtime tested with `iw dev phy0-ap0 set txpower fixed 2000`.

**Outcome**

- Download unchanged (~388 Mbps), but upload dropped to ~131 Mbps.
- Reverted to **13 dBm**; upload returned to ~220 Mbps.
- Higher power hurt the close-range client; no benefit.

### 3. Queue/rate-control tuning

**Changed (runtime, reverted)**

- AQL threshold: `24000` → `60000` → `12000` µs.
- Airtime fairness: `AIRTIME_TX|AIRTIME_RX` → off.
- ath10k-ct RC max PER threshold (`ct_special` id 7): `50` → `100`.

**Outcome**

- AQL: 392–395 Mbps down, 222 Mbps up; no change.
- Airtime off: ~398/224 Mbps; no change.
- RC PER 100: ~394 Mbps; no change.
- All restored to defaults. The AP is CPU-bound, not queue/rate-control-bound.

### 4. 5 GHz channel 149 via CSA

**Changed**

```sh
ubus call hostapd.phy0-ap0 switch_chan '{"freq":5745,"bcn_count":5,"center_freq1":5775,"bandwidth":80,"sec_channel_offset":1,"ht":true,"vht":true}'
```

**Outcome**

| Channel |     Down |       Up | Client signal | TX width          |
| ------- | -------: | -------: | ------------: | ----------------- |
| 149     | 406 Mbps | 249 Mbps |       -57 dBm | 400 Mbps @ 40 MHz |
| 36      | 396 Mbps | 227 Mbps |       -43 dBm | 400 Mbps @ 40 MHz |

- 149 did **not** fix the 40 MHz TX cap.
- Small throughput gain at the test spot, but ~14 dB worse signal; coverage trade-off.
- Reverted to **ch36**; UCI remains `channel=36`.

### 5. 2.4 GHz channel 6 → 11

**Changed**

```sh
ubus call hostapd.phy1-ap0 switch_chan '{"freq":2462,"bcn_count":5,"center_freq1":2462,"bandwidth":20,"sec_channel_offset":0,"ht":true}'
uci set wireless.radio1.channel=11
uci commit wireless
```

**Outcome**

- External scan showed ch11 cleaner than ch1 (strong neighbors) and ch6; kept 11.
- Measured 2.4 utilization on ch11 was still ~39% over a 20 s sample — own low-rate IoT traffic dominates. No throughput improvement.
- 2.4 remains the IoT band; keep it HT20.

### 6. Force TV to 5 GHz

**Changed**

- TV (`F8:B9:5A:65:E2:36`) was denied on 2.4 guest:
  - `wireless.guest2.macfilter=deny`
  - `wireless.guest2.maclist=F8:B9:5A:65:E2:36`
- First enforced at runtime with `ubus call hostapd.phy1-ap0 del_client`, then persisted and applied by reload.

**Outcome**

- TV moved to 5 GHz `CH-Guest`: RSSI about -32 dBm, AP→TV 400 Mbps, TV→AP 866 Mbps.
- Before that it sat on 2.4 at 144 Mbps PHY. This is a band-policy fix, not a general AP throughput fix.
- Kept, since the TV was the main media client.

### 7. Mainline ath10k driver + firmware

**Changed**

```sh
apk del kmod-ath10k-ct ath10k-firmware-qca99x0-ct
apk add kmod-ath10k ath10k-firmware-qca99x0
reboot
```

**Outcome**

- Firmware loaded (`10.4.1.00030-1`), but throughput dropped to **251 Mbps down / 34 Mbps up**.
- No TX rate was reported for the station; the mainline driver/firmware combination is not usable on this AP.
- Reverted to ath10k-ct.

### 8. CT full-htt firmware

**Changed**

```sh
apk add ath10k-firmware-qca99x0-ct-full-htt
reboot
```

**Outcome**

- Loaded `10.4b-ct-9980-fH-14`, but TX still 400 Mbps at 40 MHz.
- Results were variable: ~320–389 Mbps down, ~226 Mbps up.
- No improvement over standard CT; reverted to `ath10k-firmware-qca99x0-ct`.

### 9. Jumbo frames

**Evaluated, not enabled**

- AP `eth0` MTU 1500; router L2MTU 1514; R5C 1500.
- 802.11 A-MSDU max is 7935; jumbo IP frames would not fit cleanly.
- No benefit for Wi-Fi; higher latency/retry cost. Rejected.

### 10. Hardware offload / legacy driver

**Investigated**

- `ethtool -i eth0`: `ag71xx-legacy`.
- `ethtool -k eth0`: no TX checksum, no SG, no TSO/GSO; only GRO RX.
- Crypto offload is on (`ath10k_core.nohwcrypt=0`).
- `nft_flow_offload` is loaded but unused; flow offload is for routed/NAT traffic, not a wireless bridge.
- No wireless offload engine on QCA9563 (no WED/NSS/PPE).
- `net.core.netdev_budget` 300 → 600 made no difference; `time_squeeze` stayed 0.
- AP is a bridge: every wireless frame is handled by the single 750 MHz core; the switch only offloads wired↔wired.

**Outcome**

- ~400 Mbps down / ~220 Mbps up is the practical ceiling of this AP on OpenWrt.
- This is not an OpenWrt toggle; the SoC and legacy Ethernet driver lack the needed offloads.

### 11. Stock firmware research

**Not applied**

- Latest EAP245 v3 (EU/IT) stock firmware: **5.3.3 Build 20250627**.
- Build date **2025-06-27**; published **2025-08-13**.
- 5.3.3 vs 5.3.2: only firmware encryption/security algorithm; no Wi-Fi or throughput changes; rollback forbidden; minimum update FW 5.3.2.
- 5.3.2 vs 5.2.0: cluster mode, CPU utilization optimization, security, Portal auth.
- 5.2.0 vs 5.1.0: IPv6, Bonjour, band steering, IPv6 ACL/URL/guest, LLDP, diagnostics, Lock to AP, mesh standalone; several bug fixes.
- No release note mentions 80 MHz TX or throughput. The stock 50–70 MB/s was likely already provided by the stock driver/fast path, not by a recent firmware fix.

References:

- https://support.omadanetworks.com/it/download/firmware/eap245/v3/
- https://static.tp-link.com/upload/firmware/2026/202605/20260521/Release%20Note%20EAP245%203.0_5.3.3%20Build%2020250627.pdf

## Decision

Final state:

- **Firmware:** standard `ath10k-firmware-qca99x0-ct-2023.04.04-r1` + `kmod-ath10k-ct`.
- **5 GHz:** `ch36 VHT80`, `txpower 13`, `noscan=1`, `ieee80211h=0`, beamforming flags off.
- **2.4 GHz:** `ch11 HT20`, `txpower 17`, `noscan=1`.
- **Band policy:** TV MAC denied on 2.4 guest, so it stays on 5 GHz.
- **Queue tuning:** AQL, airtime fairness, and RC PER restored to defaults.
- **Channel 149:** reverted to 36.
- **iperf3 server:** stopped.

Conclusion:

- Standard ath10k-ct is the most performant/stable OpenWrt option tested. Mainline and full-htt were worse or neutral.
- Direction-verified retest: **395 Mbps upload / 217 Mbps download**. CPU load was high, but download retained idle time. Neither a hard CPU ceiling nor actual per-frame TX width was established.
- Stock firmware performance and the mechanism behind it remain unverified on this setup.

### Direction-verified width retest

Mac on CH-Admin ↔ wired R5C, channel 36 at 13 dBm, standard CT. Runtime channel-width switches only. Four TCP streams, 20 s plus 3 s warm-up, alternating upload/download. Receiver goodput in Mbps; CPU sampled over 12 s during each run.

| Width | Upload runs (Mac sends) | Download runs (R5C sends) | Median AP idle, up/down | Median loaded RTT, up/down |
| --- | --- | --- | --- | --- |
| VHT80 | 378.4 / 396.2 / 395.5 | 198.6 / 217.4 / 218.5 | 11.5% / 17.1% | 40.1 / 10.1 ms |
| VHT40 | 263.9 / 265.1 / 247.2 | 224.2 / 224.6 / 174.4 | 15.0% / 17.4% | 16.7 / 12.8 ms |
| VHT80 restored | 400.9 | 223.7 | 10.4% / 17.7% | 36.5 / 14.5 ms |

Idle RTT averaged 3.6 ms (six probes). Loaded RTT is the median of per-run median RTTs to the R5C. VHT80 increased median upload by 50% relative to VHT40; download medians differed by only 3%. Boot log identifies **qca99x0 hw2.0**, firmware `10.4b-ct-9980-fW-14-fcb240f04`, and reports invalid VHT TX rate codes; station rate samples are not independent on-air measurements. VHT80 restored and temporary iperf server stopped. No stock or second-client A/B in this retest.

Config backups on AP:

- `/root/wireless.pre-batch1.2026-12-12-181849`
- `/root/revert-ath10k.sh`
- `/root/apk-before-mainline.txt`
- `/root/firmware-5.bin.ct-standard`

## Reference commands

| Command                                                                                         | Purpose                                                  |
| ----------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| `ssh root@10.11.0.100`                                                                          | Inspect/configure the AP.                                |
| `ssh root@10.11.0.103`                                                                          | Start/stop iperf3 on the wired R5C.                      |
| `ssh admin@10.11.0.1`                                                                           | RouterOS inspection (routes, DHCP leases, bridge, PoE).  |
| `iperf3 -s -p 5201 -D`                                                                          | Temporary wired iperf3 server on R5C.                    |
| `iperf3-darwin -c 10.11.0.103 -p 5201 -t 20 -P 4 -O 3 -f m`                                     | 4-stream TCP upload (Mac sends); omit 3 s warm-up.       |
| `... -R`                                                                                        | Download (R5C sends).                                   |
| `... -P 1`                                                                                      | Single-stream test; TCP window/rate control sensitivity. |
| `iw dev phy0-ap0 info` / `station dump` / `survey dump`                                         | Channel, power, per-client rates, retries, channel busy. |
| `iwinfo phy0 info` / `assoclist`                                                                | Rates/signal per station.                                |
| `iw reg get`                                                                                    | Regulatory domain and allowed power.                     |
| `ethtool -i eth0` / `-k eth0` / `-c eth0`                                                       | Driver, offloads, coalescing.                            |
| `cat /sys/kernel/debug/ieee80211/phy0/ath10k/{fw_version,tpc_stats,ct_special}`                 | Firmware version, TX power table, CT tuning.             |
| `cat /sys/kernel/debug/ieee80211/phy0/aql_threshold`                                            | AQL queue threshold.                                     |
| `cat /proc/loadavg`, `top -bn1`, `/proc/interrupts`, `/proc/softirqs`, `/proc/net/softnet_stat` | CPU/softirq saturation and NAPI behavior.                |
| `uci set wireless... && uci commit wireless && wifi reload`                                     | Persist/apply radio config.                              |
| `ubus call hostapd.phy0-ap0 switch_chan '{"freq":5745,...}'`                                    | Graceful 5 GHz CSA to ch149.                             |
| `ubus call hostapd.phy1-ap0 switch_chan '{"freq":2462,...}'`                                    | Graceful 2.4 GHz CSA to ch11.                            |
| `ubus call hostapd.phy1-ap0 del_client '{"addr":"...","ban_time":...}'`                         | Temporary per-client 2.4 ban (TV).                       |
| `apk del/add ... && reboot`                                                                     | Test mainline/CT-full-htt firmware variants.             |
| `networksetup -setairportnetwork en0 CH-Admin`                                                  | Reconnect the MacBook to the admin SSID after reload.    |
| `curl -sL https://support.omadanetworks.com/it/download/firmware/eap245/v3/`                    | Find latest stock firmware/release notes.                |
